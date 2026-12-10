use std::ffi::CString;
use std::fmt::{self, Write as _};
use std::fs::{self, File, OpenOptions};
use std::io::{ErrorKind, Read as _, Write as _};
use std::os::unix::ffi::OsStrExt;
use std::os::unix::fs::{OpenOptionsExt as _, fchown};
use std::path::Path;

const FIELDS: [&str; 5] = ["primary", "quattro", "hwid", "hostname", "token"];
const SYNTHETIC_PRIMARY: &str = "https://primary.invalid/subscription";
const SYNTHETIC_QUATTRO: &str = "https://quattro.invalid/subscription";
const SYNTHETIC_HWID: &str = "11111111-2222-3333-4444-555555555555";
const SYNTHETIC_HOSTNAME: &str = "nixcfg-check";
const SYNTHETIC_TOKEN: &str = "0000000000000000000000000000000000000000000000000000000000000000";

#[derive(Debug, Clone, Copy)]
pub enum Failure {
    Args,
    TemplateRead,
    PrimaryInput,
    QuattroInput,
    HwidRead,
    HwidInvalid,
    UserLookup,
    Random,
    TemplateSyntax,
    TemplateFields,
    PublishHeader,
    PublishConfig,
}

impl fmt::Display for Failure {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        let message = match self {
            Failure::Args => "invalid arguments",
            Failure::TemplateRead => "cannot read configuration template",
            Failure::PrimaryInput => "primary subscription input missing or empty",
            Failure::QuattroInput => "quattro subscription input missing or empty",
            Failure::HwidRead => "cannot read hardware UUID",
            Failure::HwidInvalid => "hardware UUID is invalid",
            Failure::UserLookup => "target API header user not found",
            Failure::Random => "failed to generate controller token",
            Failure::TemplateSyntax => "invalid placeholder syntax in template",
            Failure::TemplateFields => "template missing or unknown required placeholders",
            Failure::PublishHeader => "failed to publish API header file",
            Failure::PublishConfig => "failed to publish rendered config file",
        };
        f.write_str(message)
    }
}

fn read_text(path: &Path, err: Failure) -> Result<String, Failure> {
    fs::read_to_string(path).map_err(|_| err)
}

#[cfg(target_os = "linux")]
fn read_hwid() -> Result<String, Failure> {
    read_text(Path::new("/sys/class/dmi/id/product_uuid"), Failure::HwidRead)
}

#[cfg(target_os = "macos")]
fn read_hwid() -> Result<String, Failure> {
    let output = std::process::Command::new("/usr/sbin/ioreg")
        .args(["-rd1", "-c", "IOPlatformExpertDevice"])
        .output()
        .map_err(|_| Failure::HwidRead)?;
    if !output.status.success() {
        return Err(Failure::HwidRead);
    }
    let stdout = String::from_utf8(output.stdout).map_err(|_| Failure::HwidRead)?;
    for line in stdout.lines() {
        if let Some((_, rest)) = line.split_once("\"IOPlatformUUID\"") {
            if let Some((_, rhs)) = rest.split_once('=') {
                let trimmed = rhs.trim();
                if let Some(value) = trimmed.strip_prefix('"').and_then(|s| s.strip_suffix('"')) {
                    return Ok(value.to_owned());
                }
            }
        }
    }
    Err(Failure::HwidRead)
}

#[cfg(not(any(target_os = "linux", target_os = "macos")))]
fn read_hwid() -> Result<String, Failure> {
    Err(Failure::HwidRead)
}

pub fn normalize_input(mut value: String, err: Failure) -> Result<String, Failure> {
    value.retain(|c| !c.is_whitespace() && !matches!(c, '\u{1c}'..='\u{1f}'));
    if value.is_empty() { Err(err) } else { Ok(value) }
}

pub fn normalize_hwid(value: String) -> Result<String, Failure> {
    let value = normalize_input(value, Failure::HwidInvalid)?;
    if value.len() != 36 {
        return Err(Failure::HwidInvalid);
    }
    let mut all_zero = true;
    let mut all_f = true;
    for (index, byte) in value.bytes().enumerate() {
        if matches!(index, 8 | 13 | 18 | 23) {
            if byte != b'-' {
                return Err(Failure::HwidInvalid);
            }
        } else {
            if !byte.is_ascii_hexdigit() {
                return Err(Failure::HwidInvalid);
            }
            all_zero &= byte == b'0';
            all_f &= matches!(byte, b'f' | b'F');
        }
    }
    if all_zero || all_f { Err(Failure::HwidInvalid) } else { Ok(value) }
}

fn scalar(value: &str) -> Result<String, Failure> {
    let json = serde_json::to_string(value).map_err(|_| Failure::TemplateSyntax)?;
    let mut escaped = String::with_capacity(json.len());
    for c in json.chars() {
        if matches!(c, '\u{7f}'..='\u{9f}' | '\u{2028}' | '\u{2029}') {
            write!(escaped, "\\u{:04x}", c as u32).map_err(|_| Failure::TemplateSyntax)?;
        } else {
            escaped.push(c);
        }
    }
    Ok(escaped)
}

pub fn render(
    template: &str,
    primary: &str,
    quattro: &str,
    hwid: &str,
    hostname: &str,
    token: &str,
) -> Result<String, Failure> {
    let values = [
        scalar(primary)?,
        scalar(quattro)?,
        scalar(hwid)?,
        scalar(hostname)?,
        scalar(token)?,
    ];
    let mut seen = [false; FIELDS.len()];
    let mut output = String::with_capacity(template.len());
    let mut rest = template;
    while let Some(dollar) = rest.find('$') {
        output.push_str(&rest[..dollar]);
        rest = &rest[dollar + 1..];
        if let Some(tail) = rest.strip_prefix('$') {
            output.push('$');
            rest = tail;
            continue;
        }
        let braced = rest.starts_with('{');
        let field = if braced { &rest[1..] } else { rest };
        let length = field.bytes().take_while(|c| c.is_ascii_alphanumeric() || *c == b'_').count();
        if length == 0 || field.as_bytes()[0].is_ascii_digit() {
            return Err(Failure::TemplateSyntax);
        }
        let name = &field[..length];
        rest = &field[length..];
        if braced {
            rest = rest.strip_prefix('}').ok_or(Failure::TemplateSyntax)?;
        }
        let index = FIELDS.iter().position(|candidate| *candidate == name).ok_or(Failure::TemplateFields)?;
        seen[index] = true;
        output.push_str(&values[index]);
    }
    output.push_str(rest);
    if seen.into_iter().all(|present| present) { Ok(output) } else { Err(Failure::TemplateFields) }
}

fn publish(path: &Path, content: &str, mode: u32, owner: Option<u32>, err: Failure) -> Result<(), Failure> {
    let mut temporary = path.as_os_str().to_owned();
    temporary.push(".tmp");
    let temporary = Path::new(&temporary);
    if let Err(error) = fs::remove_file(temporary) {
        if error.kind() != ErrorKind::NotFound {
            return Err(err);
        }
    }
    let published = (|| {
        let mut file = OpenOptions::new().write(true).create_new(true).mode(mode).open(temporary)?;
        file.write_all(content.as_bytes())?;
        if let Some(uid) = owner {
            fchown(&file, Some(uid), None)?;
        }
        file.sync_all()?;
        fs::rename(temporary, path)
    })();
    if published.is_err() {
        let _ = fs::remove_file(temporary);
    }
    published.map_err(|_| err)
}

fn generate_token() -> Result<String, Failure> {
    let mut random = [0u8; 32];
    File::open("/dev/urandom")
        .and_then(|mut source| source.read_exact(&mut random))
        .map_err(|_| Failure::Random)?;
    Ok(random.iter().fold(String::with_capacity(64), |mut token, byte| {
        let _ = write!(token, "{byte:02x}");
        token
    }))
}

fn run() -> Result<(), Failure> {
    let args: Vec<_> = std::env::args_os().skip(1).collect();
    if args.first().and_then(|arg| arg.to_str()) == Some("--check") {
        if args.len() != 3 {
            return Err(Failure::Args);
        }
        let template = read_text(Path::new(&args[1]), Failure::TemplateRead)?;
        let result = render(
            &template,
            SYNTHETIC_PRIMARY,
            SYNTHETIC_QUATTRO,
            SYNTHETIC_HWID,
            SYNTHETIC_HOSTNAME,
            SYNTHETIC_TOKEN,
        )?;
        return publish(Path::new(&args[2]), &result, 0o600, None, Failure::PublishConfig);
    }
    if args.first().and_then(|arg| arg.to_str()) == Some("--dry-run") {
        if args.len() != 6 {
            return Err(Failure::Args);
        }
        let hostname = args[1].to_str().ok_or(Failure::Args)?;
        let template = read_text(Path::new(&args[2]), Failure::TemplateRead)?;
        let primary = normalize_input(read_text(Path::new(&args[3]), Failure::PrimaryInput)?, Failure::PrimaryInput)?;
        let quattro = normalize_input(read_text(Path::new(&args[4]), Failure::QuattroInput)?, Failure::QuattroInput)?;
        let hwid = normalize_hwid(read_hwid()?)?;
        let token = generate_token()?;
        let result = render(&template, &primary, &quattro, &hwid, hostname, &token)?;
        return publish(Path::new(&args[5]), &result, 0o600, None, Failure::PublishConfig);
    }
    if args.len() != 7 {
        return Err(Failure::Args);
    }
    let hostname = args[0].to_str().ok_or(Failure::Args)?;
    let template = read_text(Path::new(&args[1]), Failure::TemplateRead)?;
    let primary = normalize_input(read_text(Path::new(&args[2]), Failure::PrimaryInput)?, Failure::PrimaryInput)?;
    let quattro = normalize_input(read_text(Path::new(&args[3]), Failure::QuattroInput)?, Failure::QuattroInput)?;
    let hwid = normalize_hwid(read_hwid()?)?;
    let username = CString::new(args[6].as_os_str().as_bytes()).map_err(|_| Failure::UserLookup)?;
    let account = unsafe { libc::getpwnam(username.as_ptr()) };
    if account.is_null() {
        return Err(Failure::UserLookup);
    }
    let uid = unsafe { (*account).pw_uid };
    let token = generate_token()?;
    let result = render(&template, &primary, &quattro, &hwid, hostname, &token)?;
    publish(
        Path::new(&args[5]),
        &format!("Authorization: Bearer {token}\n"),
        0o400,
        Some(uid),
        Failure::PublishHeader,
    )?;
    publish(Path::new(&args[4]), &result, 0o600, None, Failure::PublishConfig)
}

fn main() {
    if let Err(failure) = run() {
        eprintln!("Mihomo configuration rendering failed: {failure}");
        std::process::exit(1);
    }
}
