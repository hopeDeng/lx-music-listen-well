import CoreGraphics

enum FlowLayoutMath {
  struct Placement: Equatable {
    let x: CGFloat
    let y: CGFloat
  }

  struct Result: Equatable {
    let placements: [Placement]
    let height: CGFloat
  }

  static func layout(
    sizes: [CGSize],
    containerWidth: CGFloat,
    spacing: CGFloat,
    lineSpacing: CGFloat
  ) -> Result {
    var placements: [Placement] = []
    placements.reserveCapacity(sizes.count)
    var x: CGFloat = 0
    var y: CGFloat = 0
    var lineHeight: CGFloat = 0

    for size in sizes {
      if containerWidth > 0, x > 0, x + size.width > containerWidth {
        x = 0
        y += lineHeight + lineSpacing
        lineHeight = 0
      }
      placements.append(Placement(x: x, y: y))
      x += size.width + spacing
      lineHeight = max(lineHeight, size.height)
    }

    return Result(placements: placements, height: y + lineHeight)
  }
}
