import QtQuick
import QtQuick.Shapes

Item {
    id: indicator
    required property bool running
    implicitWidth: 48
    implicitHeight: 48
    readonly property bool animated: running && visible && !Theme.reducedMotion
    readonly property var contours: [
        [132, 137, 151, 165, 166, 153, 138, 131, 135, 148, 163, 165, 155, 140, 131, 132, 143, 159, 165, 159, 143, 132, 131, 140, 155, 165, 163, 148, 135, 131, 138, 153, 166, 165, 151, 137, 132, 137, 151, 165, 166, 153, 138, 131, 135, 148, 163, 165, 155, 140, 131, 132, 143, 159, 165, 159, 143, 132, 131, 140, 155, 165, 163, 148, 135, 131, 138, 153, 166, 165, 151, 137],
        [159, 154, 151, 152, 158, 163, 165, 164, 161, 155, 152, 154, 160, 165, 166, 165, 161, 155, 153, 155, 161, 165, 166, 165, 160, 154, 152, 155, 161, 164, 165, 163, 158, 152, 151, 154, 159, 163, 163, 161, 156, 150, 148, 151, 157, 160, 161, 159, 154, 149, 147, 149, 155, 159, 160, 159, 155, 149, 147, 149, 154, 159, 161, 160, 157, 151, 148, 150, 156, 161, 163, 163],
        [154, 150, 148, 147, 146, 147, 150, 153, 158, 164, 169, 171, 171, 168, 163, 159, 155, 154, 153, 154, 155, 159, 163, 168, 170, 170, 168, 163, 157, 152, 149, 147, 146, 146, 147, 150, 153, 157, 159, 159, 157, 153, 147, 142, 138, 136, 135, 134, 135, 137, 140, 144, 148, 151, 152, 151, 149, 144, 140, 137, 135, 135, 135, 136, 139, 142, 147, 153, 157, 160, 160, 158],
        [156, 154, 151, 149, 146, 143, 140, 138, 136, 136, 136, 138, 140, 143, 146, 149, 151, 154, 156, 158, 160, 162, 164, 165, 166, 166, 167, 167, 167, 166, 166, 165, 164, 162, 160, 158, 156, 154, 151, 149, 146, 143, 140, 138, 136, 136, 136, 138, 140, 143, 146, 149, 151, 154, 156, 158, 160, 162, 164, 165, 166, 166, 167, 167, 167, 166, 166, 165, 164, 162, 160, 158],
        [160, 156, 148, 141, 136, 136, 141, 148, 156, 160, 156, 148, 141, 136, 136, 141, 148, 156, 160, 156, 148, 141, 136, 136, 141, 148, 156, 160, 156, 148, 141, 136, 136, 141, 148, 156, 160, 156, 148, 141, 136, 136, 141, 148, 156, 160, 156, 148, 141, 136, 136, 141, 148, 156, 160, 156, 148, 141, 136, 136, 141, 148, 156, 160, 156, 148, 141, 136, 136, 141, 148, 156],
        [129, 130, 135, 143, 152, 161, 167, 171, 174, 175, 174, 171, 167, 161, 152, 143, 135, 130, 129, 130, 135, 143, 152, 161, 167, 171, 174, 175, 174, 171, 167, 161, 152, 143, 135, 130, 129, 130, 135, 143, 152, 161, 167, 171, 174, 175, 174, 171, 167, 161, 152, 143, 135, 130, 129, 130, 135, 143, 152, 161, 167, 171, 174, 175, 174, 171, 167, 161, 152, 143, 135, 130],
        [136, 132, 128, 124, 121, 119, 117, 116, 115, 115, 115, 116, 117, 119, 121, 124, 128, 132, 136, 142, 147, 153, 159, 165, 170, 175, 177, 178, 177, 175, 170, 165, 159, 153, 147, 142, 136, 132, 128, 124, 121, 119, 117, 116, 115, 115, 115, 116, 117, 119, 121, 124, 128, 132, 136, 142, 147, 153, 159, 165, 170, 175, 177, 178, 177, 175, 170, 165, 159, 153, 147, 142]
    ]
    readonly property var directions: contours[0].map((_, index, samples) => {
        const angle = 2 * Math.PI * index / samples.length;
        return Qt.point(Math.cos(angle), Math.sin(angle));
    })
    property real phase: 0
    readonly property int morphInterval: 650
    readonly property real frame: Theme.reducedMotion ? 0 : phase
    readonly property int step: Math.floor(frame)
    readonly property real fraction: frame - step
    readonly property real spring: {
        const frequency = Math.sqrt(200);
        const time = fraction * morphInterval / 1000;
        const angle = 0.8 * frequency * time;
        const envelope = Math.exp(-0.6 * frequency * time);
        const offset = envelope * (Math.cos(angle) + 0.75 * Math.sin(angle));
        const velocity = envelope * frequency / 0.8 * Math.sin(angle);
        return Math.abs(offset) < 0.0075 && Math.abs(velocity) < 0.46875 ? 1 : 1 - offset;
    }
    readonly property real morphFrame: step + spring
    readonly property int shapeStep: Math.floor(morphFrame)

    NumberAnimation on phase {
        from: 0
        to: indicator.contours.length * 18
        duration: indicator.morphInterval * to
        loops: Animation.Infinite
        running: indicator.animated
    }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        rotation: (140 * indicator.step + 50 * indicator.fraction + 90 * indicator.spring - 90) % 360
        ShapePath {
            strokeWidth: -1
            fillColor: Theme.primary
            PathPolyline {
                path: {
                    const shapes = indicator.contours;
                    const step = indicator.shapeStep;
                    const from = shapes[step % shapes.length];
                    const to = shapes[(step + 1) % shapes.length];
                    const progress = indicator.morphFrame - step;
                    const radiusScale = Math.min(indicator.width, indicator.height) * 19 / (48 * 178);
                    const x = indicator.width / 2;
                    const y = indicator.height / 2;
                    const points = [];
                    for (let i = 0; i < from.length; ++i) {
                        const radius = (from[i] + (to[i] - from[i]) * progress) * radiusScale;
                        const direction = indicator.directions[i];
                        points.push(Qt.point(x + radius * direction.x, y + radius * direction.y));
                    }
                    points.push(points[0]);
                    return points;
                }
            }
        }
    }
}
