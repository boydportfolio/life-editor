import Foundation
import Testing
import LifeCore
import LifeMedia
@testable import LifeEditor

@Test func namedExportPresetsPersistExactSettingsAndNeverCarryProjectRange()throws {
    let suite="life-export-presets-\(UUID())",defaults=try #require(UserDefaults(suiteName:suite))
    defer{defaults.removePersistentDomain(forName:suite)}
    #expect(try ExportPresetStore.read(in:defaults).isEmpty)
    let options=ExportOptions(format:.hevc,width:2160,height:3840,frameRate:.init(numerator:60000,denominator:1001),rangeStart:.init(value:2,timescale:1),rangeDuration:.init(value:3,timescale:1),burnInCaptions:false,videoBitRate:24_000_000,audioBitRate:256000)
    let portrait=ExportPreset(name:"Portrait performance",options:options)
    let project=ExportPreset(name:"Project delivery",options:.init())
    try ExportPresetStore.write([portrait,project],in:defaults)
    #expect(try ExportPresetStore.read(in:defaults)==[portrait,project])
    let restored=try portrait.options()
    #expect(restored.width==2160 && restored.height==3840)
    #expect(restored.frameRate==FrameRate(numerator:60000,denominator:1001))
    #expect(restored.videoBitRate==24_000_000 && restored.audioBitRate==256000 && !restored.burnInCaptions)
    #expect(restored.rangeStart==nil && restored.rangeDuration==nil)
    #expect(try project.options().width==nil && project.options().frameRate==nil)
}

@Test func exportPresetValidationRejectsMalformedAndOversizedDataWithoutReplacingSavedPresets()throws {
    let suite="life-export-preset-bounds-\(UUID())",defaults=try #require(UserDefaults(suiteName:suite))
    defer{defaults.removePersistentDomain(forName:suite)}
    let valid=ExportPreset(name:"Working",options:.init())
    try ExportPresetStore.write([valid],in:defaults)
    let before=defaults.data(forKey:ExportPresetStore.key)
    for bad in [ExportPreset(name:"",options:.init()),ExportPreset(name:String(repeating:"a",count:81),options:.init()),ExportPreset(name:"Two\nLines",options:.init()),ExportPreset(name:"Odd",options:.init(width:1919,height:1080)),ExportPreset(name:"Invalid",options:.init(videoBitRate:0))] {
        #expect(throws:(any Error).self){try ExportPresetStore.write([valid,bad],in:defaults)}
        #expect(defaults.data(forKey:ExportPresetStore.key)==before)
    }
    #expect(throws:ExportPresetError.self){try ExportPresetStore.write([valid,ExportPreset(name:"WORKING",options:.init())],in:defaults)}
    #expect(throws:ExportPresetError.self){try ExportPresetStore.write((0...100).map{ExportPreset(name:"Preset \($0)",options:.init())},in:defaults)}
    let malformed=Data("not json".utf8);defaults.set(malformed,forKey:ExportPresetStore.key)
    #expect(throws:ExportPresetError.self){try ExportPresetStore.read(in:defaults)}
    #expect(throws:ExportPresetError.self){try ExportPresetStore.write([valid],in:defaults)}
    #expect(defaults.data(forKey:ExportPresetStore.key)==malformed)
    let oversized=Data(repeating:0,count:256001);defaults.set(oversized,forKey:ExportPresetStore.key)
    #expect(throws:ExportPresetError.self){try ExportPresetStore.read(in:defaults)}
    #expect(throws:ExportPresetError.self){try ExportPresetStore.write([valid],in:defaults)}
    #expect(defaults.data(forKey:ExportPresetStore.key)==oversized)
    let future=Data(#"{"version":999,"presets":[]}"#.utf8);defaults.set(future,forKey:ExportPresetStore.key)
    #expect(throws:ExportPresetError.self){try ExportPresetStore.read(in:defaults)}
    #expect(throws:ExportPresetError.self){try ExportPresetStore.write([valid],in:defaults)}
    #expect(defaults.data(forKey:ExportPresetStore.key)==future)
    defaults.set("unexpected type",forKey:ExportPresetStore.key)
    #expect(throws:ExportPresetError.self){try ExportPresetStore.write([valid],in:defaults)}
    #expect(defaults.string(forKey:ExportPresetStore.key)=="unexpected type")
    defaults.removeObject(forKey:ExportPresetStore.key)
    try ExportPresetStore.write([valid],in:defaults)
    var updated=valid;updated.name="Updated"
    try ExportPresetStore.write([updated],in:defaults)
    #expect(try ExportPresetStore.read(in:defaults)==[updated])
}

@Test func customExportRangeRejectsOutOfBoundsRatherThanClampingAndRetainsExactEnd()throws {
    let duration=RationalTime(value:1001,timescale:30)
    let selected=try ExportRangeConfiguration.custom(start:0.25,end:2.75,sequenceDuration:duration)
    #expect(selected.start==RationalTime(value:1,timescale:4))
    #expect(selected.duration==RationalTime(value:5,timescale:2))
    let exact=try ExportRangeConfiguration.custom(start:0,end:duration.seconds,sequenceDuration:duration)
    #expect(exact.start == .zero && exact.duration==duration)
    for pair in [(-1.0,2.0),(1,1),(2,1),(0,duration.seconds+0.01),(Double.nan,1),(0,Double.infinity),(0,0.000001)] {
        #expect(throws:(any Error).self){try ExportRangeConfiguration.custom(start:pair.0,end:pair.1,sequenceDuration:duration)}
    }
}
