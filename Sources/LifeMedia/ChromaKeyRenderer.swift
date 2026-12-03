import Foundation
import CoreImage
import LifeCore

/// A basic color-distance key in the compositor's linear working space.
/// This color-distance matte is not subject segmentation or edge reconstruction.
enum ChromaKeyRenderer {
    private static let kernel = ImmutableChromaKeyKernel(CIColorKernel(source: """
        kernel vec4 lifeChromaKey(__sample source, float blueKey, float tolerance,
                                 float softness, float spill) {
            if (source.a <= 0.000001) { return source; }
            vec3 rgb = source.rgb / source.a;
            vec3 positive = max(rgb, vec3(0.0));
            float total = positive.r + positive.g + positive.b;
            if (total <= 0.000001) { return source; }
            float other = max(rgb.r, rgb.b);
            float keyChannel = rgb.g;
            vec3 key = vec3(0.0, 1.0, 0.0);
            if (blueKey > 0.5) {
                other = max(rgb.r, rgb.g);
                keyChannel = rgb.b;
                key = vec3(0.0, 0.0, 1.0);
            }
            // Exact neutrals and non-key-dominant subjects are protected even
            // when the user chooses a broad color-distance threshold.
            if (keyChannel <= other) { return source; }
            float difference = length(positive / total - key);
            float matte = smoothstep(tolerance, tolerance + max(softness, 0.000001), difference);
            float suppression = (keyChannel - other) * spill * (1.0 - matte);
            if (blueKey > 0.5) { rgb.b -= suppression; }
            else { rgb.g -= suppression; }
            float alpha = source.a * matte;
            return vec4(rgb * alpha, alpha);
        }
        """))

    private static let customKernel = ImmutableChromaKeyKernel(CIColorKernel(source: """
        kernel vec4 lifeCustomChromaKey(__sample source, vec3 key, float tolerance,
                                       float softness, float spill) {
            if (source.a <= 0.000001) { return source; }
            vec3 rgb = source.rgb / source.a;
            vec3 positive = max(rgb, vec3(0.0));
            float total = positive.r + positive.g + positive.b;
            if (total <= 0.000001) { return source; }
            vec3 chroma = positive / total;
            vec3 direction = normalize(key - vec3(1.0 / 3.0));
            // Neutral and opposing hues are protected, even at wide tolerance.
            float projection = dot(chroma - vec3(1.0 / 3.0), direction);
            if (projection <= 0.000001) { return source; }
            float difference = length(chroma - key);
            float matte = smoothstep(tolerance, tolerance + max(softness, 0.000001), difference);
            // Remove the key-facing chromatic component toward a neutral gray.
            // The direction sums to zero, preserving RGB sum before clipping.
            rgb = max(vec3(0.0), rgb - direction * projection * total * spill * (1.0 - matte));
            float alpha = source.a * matte;
            return vec4(rgb * alpha, alpha);
        }
        """))

    static func apply(_ settings: ChromaKeySettings?, to image: CIImage) -> CIImage {
        guard let settings, settings.isEnabled, settings.isValid,
              !image.extent.isInfinite, !image.extent.isNull, !image.extent.isEmpty else { return image }
        if settings.color == .custom, let sample = settings.customColor {
            let rgb = [sample.red, sample.green, sample.blue].map(WhiteBalance.linear)
            let total = rgb.reduce(0, +)
            let key = CIVector(x: rgb[0] / total, y: rgb[1] / total, z: rgb[2] / total)
            return customKernel.value?.apply(extent: image.extent, arguments: [image,
                key, settings.tolerance, settings.softness, settings.spill]) ?? image
        }
        return kernel.value?.apply(extent: image.extent, arguments: [image,
            settings.color == .blue ? 1.0 : 0.0, settings.tolerance, settings.softness, settings.spill]) ?? image
    }
}

private final class ImmutableChromaKeyKernel: @unchecked Sendable {
    let value: CIColorKernel?
    init(_ value: CIColorKernel?) { self.value = value }
}
