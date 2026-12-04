import Testing
import Foundation
import LifeCore
@testable import LifeEditor

@Test func clipToolCatalogNamesEveryExistingEditingSectionWithoutCatchall() {
    let names=Set(ClipTool.allCases.map(\.rawValue))
    #expect(!names.contains("More"))
    #expect(names.count==ClipTool.allCases.count)
    for name in ["Trim","Adjust","Filters","Transitions","Speed","Audio","Transform","Crop","Mask","Chroma key","Motion","Keyframes","Text","Timing","Arrange","Track","Mixer","Beats","Markers","Drawing","Multicam","Media","Captions","Stickers","Shapes"] {
        #expect(names.contains(name))
    }
}

@Test func clipToolCatalogSearchAcceptsPlainLanguageAndEverySearchWord() {
    #expect(ClipTool.speed.matches("slow"))
    #expect(ClipTool.adjust.matches("brightness contrast"))
    #expect(ClipTool.chroma.matches("green screen"))
    #expect(ClipTool.keyframes.matches("opacity points"))
    #expect(!ClipTool.trim.matches("trim brightness"))
    #expect(ClipTool.allCases.allSatisfy{$0.matches("")})
}

@MainActor @Test func clipToolCatalogOffersGlobalToolsAndRespectsClipCapabilities() {
    let store=EditorStore()
    #expect(ClipTool.text.isAvailable(in:store))
    #expect(ClipTool.media.isAvailable(in:store))
    #expect(!ClipTool.trim.isAvailable(in:store))
    #expect(!ClipTool.speed.isAvailable(in:store))
    let asset=MediaAsset(url:URL(fileURLWithPath:"/tmp/tool-source.wav"),kind:.audio,duration:.init(value:10,timescale:1))
    let clip=Clip(assetID:asset.id,duration:.init(value:5,timescale:1))
    store.replace(ProjectDocument(sequence:Sequence(tracks:[Track(name:"Music",kind:.audio,clips:[clip])]),assets:[asset]))
    store.selection=clip.id
    #expect(ClipTool.trim.isAvailable(in:store))
    #expect(ClipTool.speed.isAvailable(in:store))
    #expect(ClipTool.audio.isAvailable(in:store))
    #expect(!ClipTool.crop.isAvailable(in:store))
    #expect(!ClipTool.adjust.isAvailable(in:store))
    #expect(!ClipTool.mask.isAvailable(in:store))
}
