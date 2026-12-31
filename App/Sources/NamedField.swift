import SwiftUI

/// A form row with a box to type in. On the Mac the name stands left of the box and typing starts at the box's left
/// edge; on iPhone and iPad the name is the grey words inside the empty box.
struct NamedField: View {
    /// nil: the section heading above already names the box; `example` then stands inside it.
    let name: Text?
    let example: Text?
    /// The grey words on iPhone and iPad when they are more than the name.
    var phone: Text?
    @Binding var text: String
    var axis: Axis = .horizontal

    init(_ name: Text?, text: Binding<String>, example: Text? = nil, phone: Text? = nil, axis: Axis = .horizontal) {
        self.name = name; self.example = example; self.phone = phone; _text = text; self.axis = axis
    }

    // The box is set here, not only higher up: on the Mac a sheet does not take the style from the page behind it.
    var body: some View { row.textFieldStyle(.seen) }

    @ViewBuilder private var row: some View {
        #if os(macOS)
        if let name {
            LabeledContent { field.labelsHidden() } label: { name }
        } else {
            field.labelsHidden()
        }
        #else
        TextField(text: $text, prompt: phone ?? (name == nil ? example : nil), axis: axis) { name ?? example ?? Text(verbatim: "") }
        #endif
    }

    #if os(macOS)
    private var field: some View {
        TextField(text: $text, prompt: example, axis: axis) { name ?? Text(verbatim: "") }
            .multilineTextAlignment(.leading)
    }
    #endif
}
