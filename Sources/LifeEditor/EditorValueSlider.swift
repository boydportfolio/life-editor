import SwiftUI

/// A large touch-style track shared by the focused clip tools.
struct EditorValueSlider: View {
    @Binding var value: Double
    let bounds: ClosedRange<Double>
    var step: Double = 0
    var onEditingChanged: (Bool)->Void = { _ in }
    @State private var editing=false
    @Environment(\.isEnabled) private var enabled

    init(value:Binding<Double>,in bounds:ClosedRange<Double>,step:Double=0,onEditingChanged:@escaping(Bool)->Void = {_ in}) {
        _value=value;self.bounds=bounds;self.step=step;self.onEditingChanged=onEditingChanged
    }
    var body:some View {
        GeometryReader { geometry in
            let width=max(1,geometry.size.width-24)
            let fraction=max(0,min(1,(value-bounds.lowerBound)/max(0.000000001,bounds.upperBound-bounds.lowerBound)))
            ZStack(alignment:.leading) {
                Capsule().fill(.white.opacity(0.1)).frame(height:8).padding(.horizontal,12)
                Capsule().fill(Color.accentColor).frame(width:width*fraction+12,height:8).offset(x:12)
                Circle().fill(Color.white).frame(width:24,height:24).shadow(color:.black.opacity(0.25),radius:3,y:2).offset(x:width*fraction)
            }.frame(height:36).contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance:0).onChanged { gesture in
                    guard enabled else{return}
                    if !editing {editing=true;onEditingChanged(true)}
                    update(bounds.lowerBound+max(0,min(1,(gesture.location.x-12)/width))*(bounds.upperBound-bounds.lowerBound))
                }.onEnded {_ in finish()})
        }.frame(height:36).opacity(enabled ? 1:0.35)
            .accessibilityElement().accessibilityValue(String(format:"%.2f",value))
            .accessibilityAdjustableAction { direction in
                guard enabled else{return}
                onEditingChanged(true)
                update(value+(direction == .increment ? 1:-1)*(step>0 ? step:(bounds.upperBound-bounds.lowerBound)/100))
                onEditingChanged(false)
            }
            .onDisappear(perform:finish)
    }
    private func update(_ raw:Double) {
        let number=step>0 ? bounds.lowerBound+((raw-bounds.lowerBound)/step).rounded()*step:raw
        value=max(bounds.lowerBound,min(bounds.upperBound,number))
    }
    private func finish() {if editing{editing=false;onEditingChanged(false)}}
}
