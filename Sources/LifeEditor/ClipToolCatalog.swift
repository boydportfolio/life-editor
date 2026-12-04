import LifeCore

/// Every editing section has a named, searchable entry instead of a catch-all panel.
enum ClipTool:String,CaseIterable {
    case trim="Trim",adjust="Adjust",effects="Filters",luts="Color looks",transitions="Transitions",speed="Speed"
    case audio="Audio",transform="Transform",crop="Crop",mask="Mask",chroma="Chroma key"
    case motion="Motion",keyframes="Keyframes",text="Text",captions="Captions",timing="Timing"
    case arrange="Arrange",track="Track",mixer="Mixer",beats="Beats",markers="Markers"
    case stickers="Stickers",shapes="Shapes",drawing="Drawing",multicam="Multicam",media="Media"

    var symbol:String {
        switch self {
        case .trim:"crop";case .adjust:"sun.max";case .effects:"camera.filters";case .transitions:"square.on.square"
        case .luts:"cube.transparent"
        case .speed:"speedometer";case .audio:"speaker.wave.2";case .transform:"arrow.up.left.and.arrow.down.right"
        case .crop:"crop.rotate";case .mask:"circle.lefthalf.filled";case .chroma:"eyedropper.halffull"
        case .motion:"move.3d";case .keyframes:"diamond";case .text:"textformat";case .captions:"captions.bubble"
        case .timing:"clock.arrow.circlepath";case .arrange:"rectangle.3.group";case .track:"rectangle.stack"
        case .mixer:"slider.vertical.3";case .beats:"waveform.path";case .markers:"bookmark"
        case .stickers:"face.smiling";case .shapes:"shapes";case .drawing:"pencil.tip"
        case .multicam:"square.grid.2x2";case .media:"photo.on.rectangle.angled"
        }
    }
    var keywords:String {
        switch self {
        case .trim:"cut start end in out ripple"
        case .adjust:"brightness contrast exposure saturation color balance curves hsl levels"
        case .effects:"looks presets grain vhs filters"
        case .luts:"lut cube color lookup table import custom look grade"
        case .transitions:"dissolve fade wipe slide boundary"
        case .speed:"slow slower fast faster reverse ramp stretch rate pitch"
        case .audio:"volume sound gain fades mute"
        case .transform:"size position scale rotate flip framing"
        case .crop:"ratio fit fill straighten edges"
        case .mask:"shape feather invert cutout"
        case .chroma:"green blue screen key background remove"
        case .motion:"animation transform presets easing"
        case .keyframes:"automation opacity volume property curve points"
        case .text:"title font typography style layout background words"
        case .captions:"subtitles speech srt transcription timing"
        case .timing:"loop freeze extend slip roll source"
        case .arrange:"name move duplicate copy paste group link detach start duration insert overwrite"
        case .track:"layer blend reorder hide lock solo mute rename"
        case .mixer:"master limiter normalize pan eq channels loudness"
        case .beats:"tempo bpm grid rhythm metronome tap"
        case .markers:"notes bookmarks ranges navigation"
        case .stickers:"emoji image overlay"
        case .shapes:"rectangle circle line arrow"
        case .drawing:"pen highlight erase strokes"
        case .multicam:"angles camera sync switching drift"
        case .media:"import library bins favorites source"
        }
    }
    func matches(_ query:String)->Bool {
        let words=query.lowercased().split(whereSeparator:\.isWhitespace)
        let text=(rawValue+" "+keywords).lowercased()
        return words.allSatisfy{text.contains($0)}
    }
    @MainActor func isAvailable(in store:EditorStore)->Bool {
        switch self {
        case .media,.text,.captions,.mixer,.beats,.markers,.stickers,.shapes,.drawing,.multicam:return true
        case .adjust,.effects,.luts:return store.selectedAcceptsVisualEffects
        case .mask,.chroma:return store.selectedAcceptsMask
        case .transform,.crop,.motion:
            return store.selectedClip != nil && !store.selectedIsAdjustment && store.document.sequence.tracks.first{$0.clips.contains{$0.id==store.selection}}?.kind != .audio
        case .transitions:return store.selectedClip != nil && !store.selectedIsAdjustment
        case .speed:return store.selectedClip?.assetID != nil && store.selectedClip?.freezeFrame == nil && store.document.assets.first{$0.id==store.selectedClip?.assetID}?.kind != .image
        case .audio:return store.selectedClip?.assetID != nil && !store.selectedUsesOpacity && store.selectedClip?.freezeFrame == nil
        default:return store.selectedClip != nil
        }
    }
}
