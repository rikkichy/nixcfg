import QtQuick
import QtQuick.Shapes
import Quickshell.Io

Item {
    id: icon
    required property string name
    property color tint: Theme.primary
    implicitWidth: 24
    implicitHeight: 24

    FileView {
        id: svg
        path: icon.name ? Qt.resolvedUrl("icons/" + icon.name + ".svg") : ""
        preload: true
    }

    Shape {
        id: glyph
        anchors.centerIn: parent
        width: Math.min(icon.width, icon.height)
        height: width
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            scale: Qt.size(glyph.width / 24, glyph.height / 24)
            strokeWidth: -1
            fillRule: ShapePath.WindingFill
            fillColor: icon.tint
            PathSvg {
                path: {
                    if (!icon.name)
                        return "";
                    const source = svg.text();
                    const paths = /<path\b[^>]*\bd="([^"]+)"/g;
                    let data = "";
                    for (let match; (match = paths.exec(source)) !== null;)
                        data += "M0 0 " + match[1];
                    return data;
                }
            }
        }
    }
}
