import SwiftUI
import AppKit
import LifeCore
import LifeMedia

struct PreferencesView:View {
    @EnvironmentObject var store:EditorStore
    @State private var category="General"
    @State private var search=""
    @State private var width=1920
    @State private var height=1080
    @State private var numerator:Int64=30
    @State private var denominator:Int64=1
    @State private var defaultsMessage:String?
    @AppStorage("autosaveEnabled") private var autosave=true
    @AppStorage("autosaveDelay") private var autosaveDelay=2.0
    @AppStorage("libraryOnlyImport") private var libraryOnlyImport=true
    @AppStorage("defaultStillDuration") private var stillDuration=5.0
    @AppStorage("newProjectMatchSource") private var matchSource=true
    @AppStorage("defaultSnapping") private var snapping=true
    @AppStorage("defaultGridVisible") private var gridVisible=true
    @AppStorage("defaultGridMode") private var gridMode="time"
    @AppStorage("showTimelineWaveforms") private var waveforms=true
    @AppStorage("showTimelineThumbnails") private var thumbnails=true
    @AppStorage("timelineSnapTolerance") private var snapTolerance=8.0
    @AppStorage("previewMonitorVolume") private var monitorVolume=1.0
    @AppStorage("previewUseProxies") private var proxies=true
    @AppStorage("showSafeAreaDefault") private var safe=false
    @AppStorage("safeGuideMode") private var safeMode="titleAction"
    @AppStorage("metronomeDefaultGain") private var metronomeGain=0.12
    @AppStorage("metronomeDefaultSubdivisions") private var metronomeSubdivisions=false
    @AppStorage("transcriptionLocale") private var transcriptionLocale=Locale.current.identifier
    @AppStorage("cacheBudgetGB") private var budget=10.0
    @AppStorage("defaultExportFormat") private var exportFormat="h264"
    @AppStorage("defaultBurnInCaptions") private var burnIn=true
    @AppStorage("exportCustomBitRate") private var customBitRate=false
    @AppStorage("exportVideoMbps") private var videoMbps=16.0
    @AppStorage("exportAudioKbps") private var audioKbps=192.0
    private let categories=["General","Projects","Editing","Playback","Audio","Storage","Export"]
    private func shows(_ section:String,_ terms:String)->Bool {
        if search.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty{return category==section}
        let words=search.lowercased().split(whereSeparator:{$0.isWhitespace})
        let haystack=(section+" "+terms).lowercased()
        return words.allSatisfy{haystack.contains($0)}
    }
    private var hasResults:Bool {
        shows("General","autosave recovery save import library still image duration") || shows("Projects","resolution canvas dimensions frame rate fps match source defaults") || shows("Editing","snapping grid time frames beats layout workspace reset waveforms thumbnails filmstrip tolerance distance") || shows("Playback","proxy original quality safe guide title action social volume monitor") || shows("Audio","metronome volume gain subdivision transcription speech language stereo") || shows("Storage","cache budget clean disk media") || shows("Export","codec format bitrate quality video audio caption burn in")
    }
    var body:some View {
        HStack(spacing:0){
            VStack(alignment:.leading,spacing:6){
                Text("Settings").font(.title3.bold()).padding(.bottom,12)
                ForEach(categories,id:\.self){item in
                    Button{category=item;search=""}label:{Label(item,systemImage:icon(item)).frame(maxWidth:.infinity,alignment:.leading).padding(8).background(category==item && search.isEmpty ? Color.accentColor.opacity(0.2):.clear,in:RoundedRectangle(cornerRadius:6))}.buttonStyle(.plain)
                }
                Spacer()
            }.padding(16).frame(width:154)
            Divider()
            VStack(spacing:0){
                HStack{Image(systemName:"magnifyingglass");TextField("Search settings",text:$search).textFieldStyle(.plain).accessibilityLabel("Search settings");if !search.isEmpty{Button{search=""}label:{Image(systemName:"xmark.circle.fill")}.buttonStyle(.plain).accessibilityLabel("Clear settings search")}}.padding(16)
                Divider()
                if hasResults {
                    Form {
                        if shows("General","autosave recovery save import library still image duration") {
                            Section("Saving & Import") {
                                Toggle("Autosave saved projects",isOn:$autosave)
                                HStack{Text("Autosave after idle");Spacer();TextField("Seconds",value:$autosaveDelay,format:.number).frame(width:65);Text("seconds")}.disabled(!autosave)
                                Text("Recovery checkpoints remain enabled even when project autosave is off.").font(.caption).foregroundStyle(.secondary)
                                Toggle("Import to library without placing clips",isOn:$libraryOnlyImport)
                                HStack{Text("Still image duration");Spacer();TextField("Seconds",value:$stillDuration,format:.number).frame(width:65);Text("seconds")}
                            }
                        }
                        if shows("Projects","resolution canvas dimensions frame rate fps match source defaults") {
                            Section("New Project Defaults") {
                                Toggle("Match canvas and frame rate to first video",isOn:$matchSource)
                                VideoConfigurationFields(width:$width,height:$height,numerator:$numerator,denominator:$denominator).disabled(matchSource)
                                Button("Save New Project Defaults",action:saveProjectDefaults)
                                if let defaultsMessage{Text(defaultsMessage).font(.caption).foregroundStyle(.secondary)}
                            }
                        }
                        if shows("Editing","snapping grid time frames beats layout workspace reset waveforms thumbnails filmstrip tolerance distance") {
                            Section("Timeline") {
                                Toggle("Snapping",isOn:$snapping).onChange(of:snapping){_,_ in applyEditing()}
                                Toggle("Show grid",isOn:$gridVisible).onChange(of:gridVisible){_,_ in applyEditing()}
                                Picker("Grid",selection:$gridMode){Text("Time").tag("time");Text("Frames").tag("frames");Text("Beats").tag("beats")}.onChange(of:gridMode){_,_ in applyEditing()}
                                Toggle("Show waveforms",isOn:$waveforms).onChange(of:waveforms){_,_ in store.objectWillChange.send()}
                                Toggle("Show filmstrip thumbnails",isOn:$thumbnails).onChange(of:thumbnails){_,_ in store.objectWillChange.send()}
                                HStack{Text("Snap distance");Slider(value:$snapTolerance,in:2...24,step:1);Text("\(Int(snapTolerance)) px").monospacedDigit()}.onChange(of:snapTolerance){_,_ in store.objectWillChange.send()}
                                Button("Reset Workspace Layout"){
                                    UserDefaults.standard.set(0.32,forKey:"timelineFraction");UserDefaults.standard.set(260.0,forKey:"inspectorWidth");UserDefaults.standard.set(false,forKey:"timelineCollapsed")
                                    store.focused=false
                                }
                            }
                        }
                        if shows("Playback","proxy original quality safe guide title action social volume monitor") {
                            Section("Viewer") {
                                Toggle("Use proxies in main viewer",isOn:$proxies).onChange(of:proxies){_,_ in store.rebuild()}
                                Text("Exports always use full-quality media.").font(.caption).foregroundStyle(.secondary)
                                HStack{Text("Monitor volume");Slider(value:$monitorVolume,in:0...1)}.onChange(of:monitorVolume){_,_ in store.player.volume=Float(EditorPreferences.previewMonitorVolume())}
                                Text("Monitor volume never changes exports.").font(.caption).foregroundStyle(.secondary)
                                Toggle("Show safe guides at startup",isOn:$safe)
                                Picker("Guide style",selection:$safeMode){Text("Title & Action").tag("titleAction");Text("Social").tag("social")}.onChange(of:safeMode){_,value in if store.safeAreas{store.safeGuideMode=SafeGuideMode(rawValue:value) ?? .titleAction}}
                                Toggle("Show guides now",isOn:Binding(get:{store.safeAreas},set:{store.safeAreas=$0}))
                            }
                        }
                        if shows("Audio","metronome volume gain subdivision transcription speech language stereo") {
                            Section("Monitoring & Speech") {
                                Toggle("Metronome",isOn:$store.metronomeEnabled)
                                Toggle("Metronome subdivisions",isOn:$metronomeSubdivisions).onChange(of:metronomeSubdivisions){_,_ in applyEditing()}
                                HStack{Text("Metronome volume");Slider(value:$metronomeGain,in:0...1)}.onChange(of:metronomeGain){_,_ in applyEditing()}
                                Picker("Transcription language",selection:$transcriptionLocale){
                                    ForEach(transcriptionLanguages,id:\.self){identifier in Text(Locale.current.localizedString(forIdentifier:identifier) ?? identifier).tag(identifier)}
                                }.onChange(of:transcriptionLocale){_,_ in applyEditing()}
                                Text(LocalTranscription.supports(locale:Locale(identifier:transcriptionLocale)) ? "On-device speech recognition is available.":"On-device speech recognition is unavailable for this language. Manual captions and SRT remain available.").font(.caption).foregroundStyle(.secondary)
                                LabeledContent("Processing"){Text("48 kHz · stereo")}
                            }
                        }
                        if shows("Storage","cache budget clean disk media") {
                            Section("Replaceable Media Caches") {
                                LabeledContent("Used"){Text(ByteCountFormatter.string(fromByteCount:store.cacheBytes,countStyle:.file)).monospacedDigit()}
                                HStack{Text("Budget");Slider(value:$budget,in:1...100,step:1);Text("\(Int(budget)) GB").monospacedDigit()}
                                Button("Clean Caches"){store.clearCaches()}.disabled(store.playing || store.exporting || store.busy || store.preparing)
                                Text("Originals and required conversion media are preserved.").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        if shows("Export","codec format bitrate quality video audio caption burn in") {
                            Section("Delivery Defaults") {
                                Picker("Format",selection:$exportFormat){Text("H.264 · MP4").tag("h264");Text("HEVC · MP4").tag("hevc");Text("ProRes · MOV").tag("proRes");Text("WAV").tag("wav");Text("AIFF").tag("aiff");Text("M4A").tag("m4a")}
                                Toggle("Burn captions into video",isOn:$burnIn)
                                Toggle("Custom H.264 / HEVC bitrate",isOn:$customBitRate)
                                HStack{Text("Video");TextField("Mbps",value:$videoMbps,format:.number);Text("Mbps")}.disabled(!customBitRate)
                                Picker("AAC audio",selection:$audioKbps){ForEach([64.0,96,128,160,192,256,320,384,512],id:\.self){value in Text("\(Int(value)) kbps").tag(value)}}
                                Text("Canvas and frame rate default to the project. Override them in Export without changing the edit.").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }.formStyle(.grouped)
                }else{ContentUnavailableView.search(text:search)}
            }
        }.frame(width:720,height:570)
        .onAppear{store.refreshCacheUsage();let settings=EditorPreferences.initialProjectSettings();width=settings.width;height=settings.height;numerator=settings.frameRate.numerator;denominator=settings.frameRate.denominator}
    }
    private var transcriptionLanguages:[String]{Array(Set([transcriptionLocale]+LocalTranscription.supportedLocaleIdentifiers)).sorted{(Locale.current.localizedString(forIdentifier:$0) ?? $0).localizedStandardCompare(Locale.current.localizedString(forIdentifier:$1) ?? $1) == .orderedAscending}}
    private func applyEditing(){store.applyEditingPreferences()}
    private func saveProjectDefaults(){
        do{
            try VideoConfiguration.dimensions(width:width,height:height);_ = try VideoConfiguration.rate(numerator:numerator,denominator:denominator)
            let defaults=UserDefaults.standard
            defaults.set(Double(width),forKey:"newProjectWidth");defaults.set(Double(height),forKey:"newProjectHeight");defaults.set(Double(numerator),forKey:"newProjectRateNumerator");defaults.set(Double(denominator),forKey:"newProjectRateDenominator")
            defaultsMessage="Saved for new projects."
        }catch{defaultsMessage=error.localizedDescription}
    }
    private func icon(_ category:String)->String {
        switch category {case "General":"gearshape";case "Projects":"doc";case "Editing":"scissors";case "Playback":"play.rectangle";case "Audio":"waveform";case "Storage":"internaldrive";default:"square.and.arrow.up"}
    }
}
