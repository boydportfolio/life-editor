import SwiftUI

/// A large slider plus an exact, validated value. Draft typing commits once.
struct EditorNumericControl:View {
    let title:String
    @Binding var value:Double
    let range:ClosedRange<Double>
    var step:Double=0.01
    var format:String="%.2f"
    var onEditingChanged:(Bool)->Void={_ in}
    @State private var text=""
    @State private var invalid=false
    @State private var originalText=""
    @FocusState private var focused:Bool
    var body:some View {
        VStack(alignment:.leading,spacing:5){
            HStack(spacing:6){
                Text(title).font(.system(size:12,weight:.semibold)).lineLimit(2).frame(minWidth:0,maxWidth:72,alignment:.leading)
                Spacer(minLength:3)
                nudge("minus",-step)
                TextField(title,text:$text).textFieldStyle(.plain).multilineTextAlignment(.center)
                    .font(.system(size:12,weight:.medium,design:.monospaced)).padding(.vertical,9)
                    .frame(width:72).background(.white.opacity(0.07),in:RoundedRectangle(cornerRadius:9))
                    .overlay{RoundedRectangle(cornerRadius:9).stroke(invalid ? Color.orange:Color.clear)}
                    .focused($focused).onSubmit(commit)
                    .onChange(of:focused){_,active in if !active{commit()}}
                    .accessibilityLabel("\(title) exact value")
                nudge("plus",step)
            }
            EditorValueSlider(value:$value,in:range,onEditingChanged:onEditingChanged).accessibilityLabel(title)
            if invalid{Text("Enter \(String(format:format,range.lowerBound)) to \(String(format:format,range.upperBound))").font(.caption).foregroundStyle(.orange)}
        }.onAppear(perform:sync).onChange(of:value){_,_ in if !focused{sync()}}
    }
    private func nudge(_ symbol:String,_ delta:Double)->some View {
        Button{onEditingChanged(true);value=max(range.lowerBound,min(range.upperBound,value+delta));onEditingChanged(false);sync()}label:{
            Image(systemName:symbol).font(.system(size:11,weight:.semibold)).frame(width:26,height:32).background(.white.opacity(0.06),in:RoundedRectangle(cornerRadius:8))
        }.buttonStyle(.plain).accessibilityLabel("\(symbol == "plus" ? "Increase":"Decrease") \(title)")
    }
    private func sync(){text=String(format:format,value).trimmingCharacters(in:CharacterSet(charactersIn:"0123456789+-.eE").inverted);originalText=text;invalid=false}
    private func commit(){
        guard text != originalText else{return}
        guard let number=Double(text),number.isFinite,range.contains(number) else{invalid=true;return}
        invalid=false
        if number != value{onEditingChanged(true);value=number;onEditingChanged(false)}
        sync()
    }
}

struct EditorToggleCard:View {
    let title:String
    var symbol:String="checkmark"
    @Binding var isOn:Bool
    var body:some View {
        Button{isOn.toggle()}label:{
            HStack(spacing:10){Image(systemName:symbol);Text(title).fontWeight(.medium);Spacer();Image(systemName:isOn ? "checkmark.circle.fill":"circle")}
                .padding(12).background(isOn ? Color.accentColor.opacity(0.18):.white.opacity(0.06),in:RoundedRectangle(cornerRadius:12))
        }.buttonStyle(.plain).accessibilityLabel(title).accessibilityValue(isOn ? "On":"Off")
    }
}
