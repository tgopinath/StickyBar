import SwiftUI

/// A simple sketch pad. Draw with the mouse or trackpad; Add puts the drawing in the note as a picture.
struct DrawingCanvas: View {
    struct Stroke: Equatable {
        var points: [CGPoint]
        var color: Color
        var width: CGFloat
    }

    let paper: NoteColor
    var onDone: (Data?) -> Void

    @State private var strokes: [Stroke] = []
    @State private var current: Stroke?
    @State private var ink: Color = .black
    @State private var thick = false
    @State private var canvasSize: CGSize = CGSize(width: 320, height: 240)

    private var inks: [Color] { [.black, paper.swatch, Color(red: 0.86, green: 0.2, blue: 0.2), Color(red: 0.15, green: 0.42, blue: 0.9)] }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                ForEach(Array(inks.enumerated()), id: \.offset) { _, c in
                    Button { ink = c } label: {
                        Circle().fill(c).frame(width: 16, height: 16)
                            .overlay(Circle().strokeBorder(Color.primary.opacity(ink == c ? 0.8 : 0.15), lineWidth: ink == c ? 2 : 1))
                    }
                    .buttonStyle(.plain)
                    .help("Ink colour")
                }
                Divider().frame(height: 16)
                Button { thick.toggle() } label: {
                    Image(systemName: thick ? "pencil.tip" : "pencil").font(.system(size: 13, weight: thick ? .bold : .regular))
                }
                .buttonStyle(.borderless)
                .help(thick ? "Thick pen" : "Thin pen")
                Button { _ = strokes.popLast() } label: { Image(systemName: "arrow.uturn.backward") }
                    .buttonStyle(.borderless).disabled(strokes.isEmpty).help("Undo stroke")
                Button { strokes.removeAll() } label: { Image(systemName: "trash") }
                    .buttonStyle(.borderless).disabled(strokes.isEmpty).help("Clear")
                Spacer()
                Button("Cancel") { onDone(nil) }.controlSize(.small)
                Button("Add Drawing") { onDone(render()) }
                    .controlSize(.small).buttonStyle(.borderedProminent).disabled(strokes.isEmpty)
            }
            GeometryReader { geo in
                sketch(strokes + (current.map { [$0] } ?? []))
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.primary.opacity(0.12)))
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .local)
                        .onChanged { v in
                            if current == nil { current = Stroke(points: [v.location], color: ink, width: thick ? 6 : 2.5) }
                            else { current?.points.append(v.location) }
                        }
                        .onEnded { _ in
                            if let s = current { strokes.append(s) }
                            current = nil
                        })
                    .onAppear { canvasSize = geo.size }
                    .onChange(of: geo.size) { canvasSize = geo.size }
            }
            .accessibilityLabel("Drawing area")
        }
        .padding(12)
    }

    private func sketch(_ list: [Stroke]) -> some View {
        Canvas { ctx, _ in
            for s in list {
                var path = Path()
                guard let first = s.points.first else { continue }
                path.move(to: first)
                if s.points.count == 1 { path.addEllipse(in: CGRect(x: first.x - s.width / 2, y: first.y - s.width / 2, width: s.width, height: s.width)) }
                for p in s.points.dropFirst() { path.addLine(to: p) }
                ctx.stroke(path, with: .color(s.color), style: StrokeStyle(lineWidth: s.width, lineCap: .round, lineJoin: .round))
            }
        }
    }

    /// The drawing as a PNG on white, at twice the on-screen size.
    @MainActor private func render() -> Data? {
        let renderer = ImageRenderer(content: sketch(strokes).frame(width: canvasSize.width, height: canvasSize.height).background(Color.white))
        renderer.scale = 2
        guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .png, properties: [:])
    }
}
