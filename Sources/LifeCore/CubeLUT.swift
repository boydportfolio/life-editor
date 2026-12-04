import Foundation

/// A portable SDR, display-referred sRGB 3D color cube. R varies fastest.
/// Imported values are embedded; rendering never depends on the original file.
public struct CubeLUT: Codable, Equatable, Sendable {
    public static let stableID="life.lut.cube"
    public static let maximumTextBytes=16*1024*1024
    public static let maximumDocumentBytes=64*1024*1024
    public let name:String
    public let dimension:Int
    public let cubeData:Data
    public let domainMin:[Double]
    public let domainMax:[Double]
    private let validatedPayload:Bool
    public var isValid:Bool { validatedPayload }
    private static func validate(name:String,dimension:Int,cubeData:Data,domainMin:[Double],domainMax:[Double])->Bool {
        guard !name.isEmpty,name.utf8.count<=1024,!name.unicodeScalars.contains(where:CharacterSet.controlCharacters.contains),
              (2...65).contains(dimension),domainMin == [0,0,0],domainMax == [1,1,1],
              cubeData.count == dimension*dimension*dimension*16 else{return false}
        return cubeData.withUnsafeBytes { bytes in
            for index in stride(from:0,to:bytes.count,by:4) {
                let bits=UInt32(littleEndian:bytes.loadUnaligned(fromByteOffset:index,as:UInt32.self))
                let value=Float(bitPattern:bits)
                guard value.isFinite,(0...1).contains(value),index%16 != 12 || value == 1 else{return false}
            }
            return true
        }
    }
    private init(name:String,dimension:Int,cubeData:Data) {
        self.name=name;self.dimension=dimension;self.cubeData=cubeData;domainMin=[0,0,0];domainMax=[1,1,1]
        validatedPayload=Self.validate(name:name,dimension:dimension,cubeData:cubeData,domainMin:domainMin,domainMax:domainMax)
    }
    private enum CodingKeys:String,CodingKey {case name,dimension,cubeData,domainMin,domainMax}
    public init(from decoder:Decoder)throws {
        let c=try decoder.container(keyedBy:CodingKeys.self)
        name=try c.decode(String.self,forKey:.name);dimension=try c.decode(Int.self,forKey:.dimension)
        cubeData=try c.decode(Data.self,forKey:.cubeData)
        domainMin=try c.decode([Double].self,forKey:.domainMin);domainMax=try c.decode([Double].self,forKey:.domainMax)
        validatedPayload=Self.validate(name:name,dimension:dimension,cubeData:cubeData,domainMin:domainMin,domainMax:domainMax)
        guard isValid else{throw CubeLUTError.invalidCube}
    }
    public static func parse(_ data:Data,fallbackName:String)throws->Self {
        guard data.count<=maximumTextBytes else{throw CubeLUTError.tooLarge}
        guard var text=String(data:data,encoding:.utf8) else{throw CubeLUTError.encoding}
        if text.first == "\u{FEFF}"{text.removeFirst()}
        var name=fallbackName.trimmingCharacters(in:.whitespacesAndNewlines)
        var dimension:Int?,seen=Set<String>(),cube=Data(),rows=0
        for raw in text.components(separatedBy:.newlines) {
            var quoted=false,line=""
            for character in raw {
                if character == "\""{quoted.toggle()}
                if character == "#",!quoted{break}
                line.append(character)
            }
            line=line.trimmingCharacters(in:.whitespacesAndNewlines)
            if line.isEmpty{continue}
            let pieces=line.split(whereSeparator:\.isWhitespace)
            guard let first=pieces.first else{continue}
            if first == "TITLE" {
                guard rows==0,seen.insert("TITLE").inserted else{throw CubeLUTError.duplicateHeader}
                let title=line.dropFirst(5).trimmingCharacters(in:.whitespaces)
                guard title.count>=2,title.first == "\"",title.last == "\"",!title.dropFirst().dropLast().contains("\"") else{throw CubeLUTError.invalidCube}
                name=String(title.dropFirst().dropLast());continue
            }
            if first == "LUT_3D_SIZE" {
                guard rows==0,seen.insert(String(first)).inserted else{throw CubeLUTError.duplicateHeader}
                guard pieces.count==2,let size=Int(pieces[1]),(2...65).contains(size) else{throw CubeLUTError.dimension}
                dimension=size;cube.reserveCapacity(size*size*size*16);continue
            }
            if first == "DOMAIN_MIN" || first == "DOMAIN_MAX" || first == "LUT_3D_INPUT_RANGE" {
                guard rows==0,seen.insert(String(first)).inserted else{throw CubeLUTError.duplicateHeader}
                let numbers=pieces.dropFirst().compactMap{Double($0)}
                let expected:[Double]=first == "DOMAIN_MIN" ? [0,0,0]:(first == "DOMAIN_MAX" ? [1,1,1]:[0,1])
                guard pieces.count==expected.count+1,numbers==expected else{throw CubeLUTError.unsupportedDomain}
                if first == "LUT_3D_INPUT_RANGE",seen.contains("DOMAIN_MIN") || seen.contains("DOMAIN_MAX"){throw CubeLUTError.duplicateHeader}
                if first != "LUT_3D_INPUT_RANGE",seen.contains("LUT_3D_INPUT_RANGE"){throw CubeLUTError.duplicateHeader}
                continue
            }
            guard let size=dimension else{throw CubeLUTError.unsupportedFormat}
            guard pieces.count==3,let red=Float(pieces[0]),let green=Float(pieces[1]),let blue=Float(pieces[2]) else{throw CubeLUTError.unsupportedFormat}
            guard rows<size*size*size else{throw CubeLUTError.sampleCount}
            for component in [red,green,blue,Float(1)] {
                guard component.isFinite,(0...1).contains(component) else{throw CubeLUTError.sampleRange}
                var bits=component.bitPattern.littleEndian
                withUnsafeBytes(of:&bits){cube.append(contentsOf:$0)}
            }
            rows+=1
        }
        guard let dimension else{throw CubeLUTError.dimension}
        guard rows==dimension*dimension*dimension else{throw CubeLUTError.sampleCount}
        if name.isEmpty{name="Imported LUT"}
        let result=Self(name:name,dimension:dimension,cubeData:cube)
        guard result.isValid else{throw CubeLUTError.invalidCube}
        return result
    }
}

public enum CubeLUTError:Error,LocalizedError,Equatable {
    case tooLarge,documentBudget,encoding,dimension,duplicateHeader,unsupportedDomain,unsupportedFormat,sampleCount,sampleRange,invalidCube
    public var errorDescription:String? {
        switch self {
        case .tooLarge:"Choose a .cube file no larger than 16 MB."
        case .documentBudget:"Keep embedded LUT data within 64 MB per project. Remove unused LUT effects before adding more."
        case .encoding:"Choose a UTF-8 .cube text file."
        case .dimension:"Use a 3D cube with 2 to 65 points per side."
        case .duplicateHeader:"The cube contains repeated or conflicting headers."
        case .unsupportedDomain:"Use an SDR cube with an input domain of 0 to 1. Camera-log/shaper domains are not supported."
        case .unsupportedFormat:"Use a 3D .cube LUT without a 1D shaper or additional directives."
        case .sampleCount:"The cube's color count does not match its size."
        case .sampleRange:"This SDR cube requires finite color values from 0 to 1."
        case .invalidCube:"The cube data or name is invalid."
        }
    }
}
