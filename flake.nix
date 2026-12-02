{
  description = "NixOS desktop, server and macOS hosts";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    nix-cachyos-kernel.url = "github:xddxdd/nix-cachyos-kernel/release";

    nix-darwin = {
      url = "github:nix-darwin/nix-darwin/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    preservation.url = "github:nix-community/preservation/00be7f7dd1a11ae0605386f2272288de7cf33abe";

    hermes-agent.url = "github:NousResearch/hermes-agent/v0.23.5";

    spicetify-nix = {
      url = "github:Gerg-L/spicetify-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    vts-opendeck = {
      url = "github:rikkichy/vts-opendeck";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    tg-ws-proxy = {
      url = "github:Flowseal/tg-ws-proxy";
      flake = false;
    };

    waydroid-nvidia = {
      url = "github:yigexuanmu/waydroid-nvidia-nix/28a092527b56f3ddba4592083bc7154d84599d79";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    { self, nixpkgs, home-manager, ... }@inputs:
    let
      nixcfgPath = "/etc/nixos";
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      darwinPkgs = nixpkgs.legacyPackages.aarch64-darwin;
      homeManager = {
        useGlobalPkgs = true;
        useUserPackages = true;
        extraSpecialArgs = { inherit inputs nixcfgPath; };
      };

      overlay = import ./hosts/nix/pkgs/overlay.nix { inherit inputs; };
      desktopPkgs = self.nixosConfigurations.nix.pkgs;
      cacheTargets = {
        inherit (desktopPkgs) tg-ws-proxy google-sans-rounded vpn;
      };
    in
    {
      cacheTargets.${system} = cacheTargets;
      packages.${system} = cacheTargets // {
        install = pkgs.callPackage ./install.nix { };
        filen-beta = pkgs.callPackage ./common/pkgs/filen-beta.nix { };
        hysteria-setup = pkgs.callPackage ./hysteria-setup.nix { };
        attic-setup = pkgs.callPackage ./attic-setup.nix { };
        secureboot-setup = pkgs.callPackage ./secureboot-setup.nix { };
        vts-opendeck = inputs.vts-opendeck.packages.${system}.default;
      };
      packages.aarch64-darwin = {
        filen-beta = darwinPkgs.callPackage ./common/pkgs/filen-beta.nix { };
        hysteria-setup = darwinPkgs.callPackage ./hysteria-setup.nix { };
      };

      nixosConfigurations.nixos-server = nixpkgs.lib.nixosSystem {
        specialArgs = { inherit inputs nixcfgPath; };
        modules = [
          ./hosts/nixos-server
          home-manager.nixosModules.home-manager
          {
            home-manager = homeManager // {
              backupFileExtension = "before-home-manager";
              users.ri = import ./hosts/nixos-server/home.nix;
            };
          }
        ];
      };

      darwinConfigurations.ne = inputs.nix-darwin.lib.darwinSystem {
        specialArgs = { inherit inputs nixcfgPath; };
        modules = [
          ./hosts/ne
          home-manager.darwinModules.home-manager
          {
            home-manager = homeManager // {
              backupFileExtension = "before-nix-darwin";
              users.rii = import ./hosts/ne/home.nix;
            };
          }
        ];
      };

      nixosConfigurations.nix = nixpkgs.lib.nixosSystem {
        specialArgs = { inherit inputs nixcfgPath; };
        modules = [
          ./hosts/nix
          ./common/modules/nixos-mihomo-secrets.nix

          { nixpkgs.overlays = [ overlay inputs.nix-cachyos-kernel.overlays.pinned ]; }

          home-manager.nixosModules.home-manager
          { home-manager = homeManager // { users.ri = import ./hosts/nix/home.nix; }; }
        ];
      };
    };
}
