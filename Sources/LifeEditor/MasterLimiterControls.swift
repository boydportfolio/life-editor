import SwiftUI
import LifeCore

struct MasterLimiterControls:View {
    @ObservedObject var store:EditorStore
    @State private var expanded=false
    private var settings:MasterLimiterSettings{store.document.sequence.settings.masterLimiter ?? .init()}
    private var editable:Bool{!store.terminating && store.placementProposal==nil && !(store.playing && store.switchArmed)}
    var body:some View {
        VStack(spacing:6){
            Toggle("Master limiter",isOn:Binding(get:{settings.isEnabled},set:{value in update{$0.isEnabled=value}}))
                .accessibilityLabel("Limit summed master mix peaks")
                .help("Process the summed mix after master gain, independently of clip limiters")
            if settings.isEnabled {
                DisclosureGroup("Mix ceiling",isExpanded:$expanded){
                    VStack(spacing:8){
                        HStack{Text("Ceiling");Spacer();Text(String(format:"%.1f dBTP",settings.ceilingDBTP)).monospacedDigit()}
                        Slider(value:Binding(get:{settings.ceilingDBTP},set:{value in update{$0.ceilingDBTP=value}}),in:-12...0,onEditingChanged:gesture)
                            .accessibilityLabel("Master limiter true peak ceiling")
                        HStack{Text("Release");Spacer();Text(String(format:"%.0f ms",settings.releaseMS)).monospacedDigit()}
                        Slider(value:Binding(get:{settings.releaseMS},set:{value in update{$0.releaseMS=value}}),in:10...1000,onEditingChanged:gesture)
                            .accessibilityLabel("Master limiter release in milliseconds")
                        Button("Reset limiter"){store.setMasterLimiter(nil)}.help("Remove master limiting without changing clip audio or master gain")
                    }.padding(.top,6)
                }
                .help("Four-times oversampled 48 kHz PCM ceiling; resampling and encoding may change delivery peaks")
            }
        }.disabled(!editable)
    }
    private func update(_ change:(inout MasterLimiterSettings)->Void){var next=settings;change(&next);store.setMasterLimiter(next)}
    private func gesture(_ active:Bool){if active{store.beginGesture()}else{store.endGesture()}}
}
