import SwiftUI

/// Refined custom slider with thin pill track, accent fill, hover expansion, and click-to-seek.
public struct StyledSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    var tint: Color = .accentColor
    var trackColor: Color = Color.secondary.opacity(0.22)
    var thumbColor: Color = .white
    var onEditingChanged: ((Bool) -> Void)? = nil

    @State private var isHovering = false
    @State private var isDragging = false

    public init(
        value: Binding<Double>,
        in range: ClosedRange<Double>,
        tint: Color = .accentColor,
        trackColor: Color = Color.secondary.opacity(0.22),
        thumbColor: Color = .white,
        onEditingChanged: ((Bool) -> Void)? = nil
    ) {
        self._value = value
        self.range = range
        self.tint = tint
        self.trackColor = trackColor
        self.thumbColor = thumbColor
        self.onEditingChanged = onEditingChanged
    }

    private var progress: Double {
        let span = range.upperBound - range.lowerBound
        guard span > 0 else { return 0 }
        return min(1, max(0, (value - range.lowerBound) / span))
    }

    public var body: some View {
        GeometryReader { geo in
            let width = max(1, geo.size.width)
            let trackHeight: CGFloat = (isHovering || isDragging) ? 6 : 4
            let thumbSize: CGFloat = isDragging ? 15 : (isHovering ? 13 : 10)
            let fillWidth = width * progress
            let thumbX = min(max(thumbSize / 2, fillWidth), width - thumbSize / 2)

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(trackColor)
                    .frame(height: trackHeight)

                Capsule()
                    .fill(tint)
                    .frame(width: max(trackHeight, fillWidth), height: trackHeight)

                Circle()
                    .fill(thumbColor)
                    .overlay(
                        Circle()
                            .stroke(tint.opacity(0.85), lineWidth: 1.5)
                    )
                    .shadow(color: .black.opacity(0.22), radius: 2.5, y: 1)
                    .frame(width: thumbSize, height: thumbSize)
                    .position(x: thumbX, y: geo.size.height / 2)
                    .opacity((isHovering || isDragging) ? 1.0 : 0.88)
            }
            .frame(height: geo.size.height)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        if !isDragging {
                            isDragging = true
                            onEditingChanged?(true)
                        }
                        let ratio = min(1, max(0, drag.location.x / width))
                        value = range.lowerBound + ratio * (range.upperBound - range.lowerBound)
                    }
                    .onEnded { _ in
                        isDragging = false
                        onEditingChanged?(false)
                    }
            )
            .onHover { hovering in
                #if os(macOS)
                if hovering { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
                #endif
                withAnimation(.easeInOut(duration: 0.14)) {
                    isHovering = hovering
                }
            }
        }
        .frame(height: 18)
    }
}
