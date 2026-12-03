import Foundation
import Testing
import LifeCore
import LifeMedia
@testable import LifeEditor

@Test func savedTextAppearancePreservesMissingFontAndNestedStylingAcrossStorage()throws {
    let suite="life-title-style-\(UUID())",defaults=try #require(UserDefaults(suiteName:suite))
    defer{defaults.removePersistentDomain(forName:suite)}
    let style=TitleStyle(fontName:"NotInstalled-LifeEditor-Display",x:0.3,y:0.2,color:.init(red:0.9,green:0.2,blue:0.3),background:.black,outlineWidth:3,outlineColor:.white,backgroundStyle:.init(shape:.pill,padding:22,borderWidth:2,borderColor:.white,shadowColor:.black,shadowBlur:8),typography:.init(alignment:.left,letterSpacing:2,lineSpacing:7))
    let preset=TitleStylePreset(name:"Performance lyrics",title:.init(text:"Never saved words",fontSize:42,style:style,animation:.init(kind:.bounce)))
    try TitleStylePresetStore.write([preset],in:defaults)
    #expect(try TitleStylePresetStore.read(in:defaults)==[preset])
    let data=try #require(defaults.data(forKey:TitleStylePresetStore.key)),json=String(decoding:data,as:UTF8.self)
    #expect(!json.contains("Never saved words"))
    #expect(!json.contains("bounce"))
    #expect(preset.style.fontName=="NotInstalled-LifeEditor-Display")
    #expect(preset.style.backgroundStyle==style.backgroundStyle && preset.style.typography==style.typography)
}

@MainActor @Test func savedTextStyleChangesOnlyAppearanceAndUndoesExactly()throws {
    let source=TitleContent(text:"Source words",fontSize:76,style:.init(fontName:"Georgia",x:0.1,y:0.1,color:.init(red:0.3,green:0.8,blue:0.9),background:.black,outlineWidth:2,backgroundStyle:.init(shape:.speechBubble,padding:16),typography:.init(alignment:.right,letterSpacing:3,lineSpacing:4)),animation:.init(kind:.bounce))
    let preset=TitleStylePreset(name:"Speaker",title:source)
    var wordTiming=TitleWordTiming(text:"Keep these words",evaluationOffset:.init(value:1,timescale:4),timeScale:.init(value:2,timescale:1))
    wordTiming.words[0].start = .zero;wordTiming.words[0].end = .init(value:1,timescale:2)
    let title=TitleContent(text:"Keep these words",fontSize:30,style:.init(fontName:"Helvetica-Bold",x:0.65,y:0.75),animation:.init(kind:.slide,duration:0.75,evaluationOffset:.init(value:1,timescale:3),timeScale:.init(value:3,timescale:2),direction:2),wordTiming:wordTiming)
    let clip=Clip(name:"Target cue",start:.init(value:2,timescale:1),duration:.init(value:3,timescale:1),opacity:.init(points:[.init(time:.zero,value:0.5)]),title:title,effects:[NativeEffectRegistry.make("life.adjust.saturation")],visual:.init(scaleX:1.2,scaleY:1.2))
    let project=ProjectDocument(sequence:.init(tracks:[.init(name:"Captions",kind:.caption,clips:[clip])]))
    let store=EditorStore();store.replace(project);store.selection=clip.id
    store.applySavedTextStyle(preset)
    let result=try #require(store.selectedClip),changed=store.document
    #expect(result.title?.fontSize==76 && result.title?.style?.fontName=="Georgia")
    #expect(result.title?.style?.backgroundStyle==source.style?.backgroundStyle)
    #expect(result.title?.style?.typography==source.style?.typography)
    #expect(result.title?.style?.x==0.65 && result.title?.style?.y==0.75)
    #expect(result.title?.text==title.text && result.title?.wordTiming==wordTiming)
    #expect(result.title?.animation==title.animation)
    var unchanged=result;unchanged.title=clip.title
    #expect(unchanged==clip)
    #expect(try ProjectDocument.decode(changed.encoded())==changed)
    store.undo();#expect(store.document==project)
    store.redo();#expect(store.document==changed)
    store.undo()
    store.toggleTrack(project.sequence.tracks[0].id,property:"lock")
    let locked=store.document
    store.applySavedTextStyle(preset);#expect(store.document==locked)
}

@Test func savedTextStyleValidationRetainsUnreadableAndRejectsInvalidOrDuplicateStyles()throws {
    let suite="life-title-style-bounds-\(UUID())",defaults=try #require(UserDefaults(suiteName:suite))
    defer{defaults.removePersistentDomain(forName:suite)}
    let valid=TitleStylePreset(name:"Valid",title:.init(text:"Text"))
    try TitleStylePresetStore.write([valid],in:defaults)
    let original=defaults.data(forKey:TitleStylePresetStore.key)
    var badFont=valid;badFont.style.fontName=String(repeating:"a",count:513)
    var badSize=valid;badSize.fontSize=5000
    var badBackground=valid;badBackground.style.backgroundStyle = .init(padding:1000)
    var duplicate=valid;duplicate.id=UUID();duplicate.name="VALID"
    for bad in [TitleStylePreset(name:"",title:.init(text:"Text")),badFont,badSize,badBackground,duplicate] {
        #expect(throws:(any Error).self){try TitleStylePresetStore.write([valid,bad],in:defaults)}
        #expect(defaults.data(forKey:TitleStylePresetStore.key)==original)
    }
    #expect(throws:TitleStylePresetError.self){try TitleStylePresetStore.write((0...100).map{TitleStylePreset(name:"Style \($0)",title:.init(text:"Text"))},in:defaults)}
    for data in [Data("not json".utf8),Data(repeating:0,count:256001),Data(#"{"version":999,"presets":[]}"#.utf8)] {
        defaults.set(data,forKey:TitleStylePresetStore.key)
        #expect(throws:TitleStylePresetError.self){try TitleStylePresetStore.read(in:defaults)}
        #expect(throws:TitleStylePresetError.self){try TitleStylePresetStore.write([valid],in:defaults)}
        #expect(defaults.data(forKey:TitleStylePresetStore.key)==data)
    }
    defaults.set("unexpected type",forKey:TitleStylePresetStore.key)
    #expect(throws:TitleStylePresetError.self){try TitleStylePresetStore.write([valid],in:defaults)}
    #expect(defaults.string(forKey:TitleStylePresetStore.key)=="unexpected type")
    defaults.removeObject(forKey:TitleStylePresetStore.key)
    try TitleStylePresetStore.write([valid],in:defaults)
    var updated=valid;updated.name="Updated"
    try TitleStylePresetStore.write([updated],in:defaults)
    #expect(try TitleStylePresetStore.read(in:defaults)==[updated])
    #expect(throws:TextPresetError.self){try valid.applying(to:Clip(duration:.init(value:1,timescale:1)))}
}
