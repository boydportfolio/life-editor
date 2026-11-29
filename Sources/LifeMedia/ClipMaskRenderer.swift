import Foundation
import CoreImage
import LifeCore

/// Static canvas-space masks are evaluated before the clip's visual transform.
/// Multiplying every premultiplied component preserves source transparency and
/// reveals lower layers; inversion complements coverage, never source alpha.
enum ClipMaskRenderer {
    private static let kernel = ImmutableClipMaskKernel(CIColorKernel(source: """
        kernel vec4 lifeClipMask(__sample source, vec2 center, vec2 radius,
                                float feather, float ellipse, float inverted) {
            vec2 p = abs(destCoord() - center);
            vec2 q = p - radius;
            float signedDistance = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0);
            if (ellipse > 0.5) {
                float k0 = length(p / radius);
                float k1 = length(p / (radius * radius));
                signedDistance = k1 > 0.000001 ? k0 * (k0 - 1.0) / k1 : -min(radius.x, radius.y);
                signedDistance = max(signedDistance, -min(radius.x, radius.y));
            }
            float edgeWidth = max(1.0, feather);
            float coverage = 1.0 - smoothstep(-edgeWidth * 0.5, edgeWidth * 0.5, signedDistance);
            if (inverted > 0.5) { coverage = 1.0 - coverage; }
            return source * coverage;
        }
        """))

    static func apply(_ mask: ClipMask?, to image: CIImage, canvas: CGRect) -> CIImage {
        guard let mask, mask.isValid,
              canvas.width.isFinite, canvas.height.isFinite, canvas.minX.isFinite, canvas.minY.isFinite,
              canvas.width > 0, canvas.height > 0,
              !image.extent.isInfinite, !image.extent.isNull, !image.extent.isEmpty else { return image }
        let center = CIVector(x: canvas.minX + (mask.x + mask.width / 2) * canvas.width,
                              y: canvas.maxY - (mask.y + mask.height / 2) * canvas.height)
        // Subpixel radii stay representable by the kernel even for imported
        // geometry approaching zero. This never expands an input image extent.
        let radius = CIVector(x: max(0.0001, mask.width * canvas.width / 2),
                              y: max(0.0001, mask.height * canvas.height / 2))
        return kernel.value?.apply(extent: image.extent, arguments: [image, center, radius,
            mask.feather * min(canvas.width, canvas.height), mask.shape == .ellipse ? 1.0 : 0.0,
            mask.inverted ? 1.0 : 0.0]) ?? image
    }
}

private final class ImmutableClipMaskKernel: @unchecked Sendable {
    let value: CIColorKernel?
    init(_ value: CIColorKernel?) { self.value = value }
}
