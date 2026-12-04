import CoreImage
import LifeCore

/// Display-referred SDR sRGB cubes are evaluated inside the shared native graph.
/// Core Image converts between the composition's linear space and LUT space.
enum CubeLUTRenderer {
    static func apply(_ lut:CubeLUT,to input:CIImage)->CIImage {
        guard (2...65).contains(lut.dimension),lut.cubeData.count==lut.dimension*lut.dimension*lut.dimension*16,
              let space=CGColorSpace(name:CGColorSpace.sRGB) else{return input}
        return input.applyingFilter("CIColorCubeWithColorSpace",parameters:[
            "inputCubeDimension":lut.dimension,"inputCubeData":lut.cubeData,"inputColorSpace":space
        ]).cropped(to:input.extent)
    }
}
