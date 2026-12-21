import Foundation
import Testing
@testable import LifeCore

private func cubeText(size:Int=2,swap:Bool=false)->String {
    var lines=["TITLE \"Portable look\"","LUT_3D_SIZE \(size)","DOMAIN_MIN 0 0 0","DOMAIN_MAX 1 1 1"]
    for blue in 0..<size {for green in 0..<size {for red in 0..<size {
        let r=Double(red)/Double(size-1),g=Double(green)/Double(size-1),b=Double(blue)/Double(size-1)
        lines.append("\(swap ? b:r) \(g) \(swap ? r:b)")
    }}}
    return lines.joined(separator:"\n")
}
@Test func cubeLUTParsesRedFastestAndRoundTripsEmbeddedPayload()throws {
    let lut=try CubeLUT.parse(Data(("\u{FEFF}# example\r\n"+cubeText()).utf8),fallbackName:"fallback")
    #expect(lut.name=="Portable look");#expect(lut.dimension==2);#expect(lut.cubeData.count==128)
    let floats=lut.cubeData.withUnsafeBytes{Array($0.bindMemory(to:Float.self))}
    #expect(Array(floats[4..<8]) == [1,0,0,1])
    #expect(try JSONDecoder().decode(CubeLUT.self,from:JSONEncoder().encode(lut))==lut)
    let legacy=Data(#"{"id":"11111111-1111-1111-1111-111111111111","stableID":"life.filter.clean","parameters":{},"strength":1,"seed":0,"isEnabled":true}"#.utf8)
    #expect(try JSONDecoder().decode(EffectInstance.self,from:legacy).cubeLUT==nil)
}
@Test func cubeLUTRejectsUnsupportedCorruptAndUnboundedInputs()throws {
    let valid=cubeText()
    for bad in [valid+"\n0 0 0",valid.replacingOccurrences(of:"LUT_3D_SIZE 2",with:"LUT_3D_SIZE 1"),valid.replacingOccurrences(of:"DOMAIN_MIN 0 0 0",with:"DOMAIN_MIN -1 -1 -1"),valid.replacingOccurrences(of:"DOMAIN_MIN 0 0 0",with:"DOMAIN_MIN 0 invalid 0 0"),valid+"\nLUT_1D_SIZE 2",valid.replacingOccurrences(of:"LUT_3D_SIZE 2",with:"LUT_3D_SIZE 2\nLUT_3D_SIZE 2"),valid.replacingOccurrences(of:"0.0 0.0 0.0",with:"nan 0 0"),String(valid.split(separator:"\n").dropLast().joined(separator:"\n"))] {
        #expect(throws:CubeLUTError.self){try CubeLUT.parse(Data(bad.utf8),fallbackName:"Bad")}
    }
    #expect(throws:CubeLUTError.tooLarge){try CubeLUT.parse(Data(repeating:32,count:CubeLUT.maximumTextBytes+1),fallbackName:"Large")}
    #expect(throws:CubeLUTError.encoding){try CubeLUT.parse(Data([0xff]),fallbackName:"Binary")}
}
@MainActor @Test func cubeLUTPersistsPackageSplitsUndoesAndRejectsWrongEffects()throws {
    let lut=try CubeLUT.parse(Data(cubeText(swap:true).utf8),fallbackName:"Swap")
    let effect=EffectInstance(stableID:CubeLUT.stableID,cubeLUT:lut)
    let clip=Clip(duration:.init(value:2,timescale:1),title:.init(text:"Color"),effects:[effect])
    let document=ProjectDocument(sequence:.init(tracks:[.init(name:"Title",kind:.title,clips:[clip])]))
    let editor=ProjectEditor(document:document)
    try editor.perform(.split(clipID:clip.id,at:.init(value:1,timescale:1)))
    #expect(editor.document.sequence.tracks[0].clips.allSatisfy{$0.effects?.first?.cubeLUT==lut})
    editor.undo();#expect(editor.document==document)
    let root=FileManager.default.temporaryDirectory.appendingPathComponent("life-lut-"+UUID().uuidString+".lifeproj")
    defer{try? FileManager.default.removeItem(at:root)}
    try ProjectPackage.write(document,to:root)
    #expect(try ProjectPackage.read(from:root)==document)
    var invalid=document;invalid.sequence.tracks[0].clips[0].effects?[0].stableID="life.filter.clean"
    #expect(throws:CubeLUTError.invalidCube){try invalid.validate()}
    invalid=document;invalid.sequence.tracks[0].clips[0].effects?[0].cubeLUT=nil
    #expect(throws:CubeLUTError.invalidCube){try invalid.validate()}
    var legacy=document;legacy.version=20;legacy.sequence.tracks[0].clips[0].effects=nil
    #expect(try ProjectDocument.decode(JSONEncoder().encode(legacy)).version==ProjectDocument.currentVersion)
}

@Test func cubeLUTSupports65AndEnforcesAggregateBudgetAndTamperedPayloads()throws {
    let lut=try CubeLUT.parse(Data(cubeText(size:65).utf8),fallbackName:"Large look")
    #expect(lut.dimension==65 && lut.cubeData.count==65*65*65*16)
    let effects=(0..<16).map{_ in EffectInstance(stableID:CubeLUT.stableID,cubeLUT:lut)}
    let clip=Clip(duration:.init(value:1,timescale:1),title:.init(text:"Test"),effects:effects)
    let document=ProjectDocument(sequence:.init(tracks:[.init(name:"Test",kind:.title,clips:[clip])]))
    #expect(throws:CubeLUTError.documentBudget){try document.validate()}
    var json=try #require(JSONSerialization.jsonObject(with:JSONEncoder().encode(lut)) as? [String:Any])
    json["cubeData"]=Data([0,0,0,0]).base64EncodedString()
    #expect(throws:CubeLUTError.invalidCube){try JSONDecoder().decode(CubeLUT.self,from:JSONSerialization.data(withJSONObject:json))}
    json["dimension"]=Int.max
    #expect(throws:CubeLUTError.invalidCube){try JSONDecoder().decode(CubeLUT.self,from:JSONSerialization.data(withJSONObject:json))}
}
