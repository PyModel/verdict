import SwiftUI
import VerdictDomain

struct QuestionTemplateMenu: View {
    @Binding var set: DraftQuestionSet
    @AppStorage("decisionQuestionTemplates.v1") private var data = Data()
    @State private var name = ""
    @State private var naming = false
    @State private var deleting: QuestionTemplate?
    @State private var failure: String?

    var body: some View {
        let library = try? QuestionTemplate.decodeLibrary(data)
        Menu("Templates", systemImage: "square.stack") {
            if let library {
                Button("Save Questions…") {
                    name = ""
                    naming = true
                }
                .disabled(set.selection == .preset || set.resolve(defaults: []) == nil)
                if library.isEmpty {
                    Text("Complete a single or multiple question set to save it.")
                } else {
                    Divider()
                    ForEach(library) { item in
                        Button(item.name) { set = item.questionSet }
                    }
                    Menu("Delete Template") {
                        ForEach(library) { item in
                            Button(item.name) { deleting = item }
                        }
                    }
                }
            } else {
                Text("Could not read saved templates. The originals are unchanged.")
            }
        }
        .fixedSize()
        .sheet(isPresented: $naming) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Save Questions").font(.headline)
                Text("Only the questions and answer labels are saved on this Mac.")
                TextField("Template name", text: $name)
                let item = QuestionTemplate(name: name, set: set)
                let duplicate = library?.contains { $0.id == item?.id } == true
                if duplicate { Text("This name is already in use.").foregroundStyle(.secondary) }
                if name.trimmingCharacters(in: .whitespacesAndNewlines).count > 80 {
                    Text("Use up to 80 characters.").foregroundStyle(.secondary)
                }
                HStack {
                    Spacer()
                    Button("Cancel") { naming = false }.keyboardShortcut(.cancelAction)
                    Button("Save") {
                        guard let item, let library, !duplicate else { return }
                        save(library + [item])
                        naming = false
                    }
                    .disabled(item == nil || duplicate || library == nil)
                    .keyboardShortcut(.defaultAction)
                }
            }
            .padding(22)
            .frame(width: 380)
        }
        .alert("Delete template?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { item in
            Button("Delete", role: .destructive) {
                if let library { save(library.filter { $0.id != item.id }) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { item in
            Text("Delete “\(item.name)” from this Mac? Your draft will stay open.")
        }
        .alert("Could not save questions", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            Button("OK") {}
        } message: { Text(failure ?? "") }
    }

    private func save(_ library: [QuestionTemplate]) {
        do {
            let encoded = try JSONEncoder().encode(library)
            guard encoded.count <= 512 * 1024 else { throw CocoaError(.fileWriteOutOfSpace) }
            data = encoded
        } catch {
            failure = error.localizedDescription
        }
    }
}
