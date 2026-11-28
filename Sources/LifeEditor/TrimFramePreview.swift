import SwiftUI
import LifeCore
import LifeMedia

struct TrimFramePreview:Equatable {
    let asset:MediaAsset
    let sourceTime:RationalTime
    let incoming:Bool
}

/// One decoder serves a coalesced latest request. Fast pointer motion never
/// queues an unbounded collection of native image generators.
@MainActor final class TrimFramePreviewLoader:ObservableObject {
    typealias Thumbnail = @MainActor (TrimFramePreview)async throws->CGImage
    @Published private(set) var image:CGImage?
    @Published private(set) var loading=false
    private var desired:TrimFramePreview?
    private var pending:TrimFramePreview?
    private var job:Task<Void,Never>?
    private let thumbnail:Thumbnail
    init(thumbnail:@escaping Thumbnail = {try await MediaPipeline().thumbnail(asset:$0.asset,at:$0.sourceTime)}){self.thumbnail=thumbnail}
    func request(_ request:TrimFramePreview?){
        guard desired != request else{return}
        desired=request;pending=request;image=nil;loading=request != nil
        if request != nil{start()}
    }
    private func start(){
        guard job==nil,pending != nil else{return}
        job=Task{@MainActor in
            defer{job=nil;if pending != nil{start()}}
            while !Task.isCancelled,let request=pending {
                pending=nil
                let frame=try? await thumbnail(request)
                if !Task.isCancelled,desired==request{image=frame;loading=false}
            }
        }
    }
    func cancel(){desired=nil;pending=nil;image=nil;loading=false;job?.cancel()}
}

struct TimelineTrimFrameOverlay:View {
    @ObservedObject var store:EditorStore
    @StateObject private var loader=TrimFramePreviewLoader()
    var body:some View {
        VStack(alignment:.leading,spacing:4){
            if let request=store.trimFramePreview {
                VStack(alignment:.leading,spacing:4){
                    ZStack{Color.black;if let image=loader.image{Image(decorative:image,scale:1).resizable().scaledToFit()}else if loader.loading{ProgressView().controlSize(.small)}else{Image(systemName:"photo.badge.exclamationmark").foregroundStyle(.secondary)}}.frame(width:160,height:90)
                    Text((request.incoming ? "In":"Last frame")+String(format:" · %.3f s",request.sourceTime.seconds)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }.padding(6).background(.black.opacity(0.85),in:RoundedRectangle(cornerRadius:6))
            }
            Spacer(minLength:0)
        }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading).padding(16)
            .allowsHitTesting(false).accessibilityHidden(true)
            .onChange(of:store.trimFramePreview,initial:true){_,request in loader.request(request)}
            .onDisappear{loader.cancel()}
    }
}
