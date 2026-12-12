import SwiftUI
import VerdictDomain

struct DecisionQuestionsField: View {
    @Binding var set: DraftQuestionSet
    let defaults: [DecisionQuestion]

    var body: some View {
        VStack(alignment: .leading, spacing: DashboardMetrics.medium) {
            HStack {
                Text("Questions").font(.headline)
                Spacer()
                QuestionTemplateMenu(set: $set)
            }
            Picker("Questions", selection: Binding(get: { set.selection }, set: { set.select($0) })) {
                Text("Mode defaults").tag(DraftQuestionSet.Selection.preset)
                Text("Single").tag(DraftQuestionSet.Selection.single)
                Text("Multiple").tag(DraftQuestionSet.Selection.multiple)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            if set.selection == .preset {
                ForEach(defaults, id: \.key) { question in
                    LabeledContent(question.title, value: question.kind.displayName)
                        .font(.callout)
                }
            } else {
                ForEach($set.questions) { $question in
                    let id = question.id
                    if set.selection == .multiple || question.id == set.questions.first?.id {
                        VStack(alignment: .leading, spacing: DashboardMetrics.small) {
                            HStack {
                                Text("Question").font(.subheadline.bold())
                                Spacer()
                                if set.selection == .multiple && set.questions.count > 2 {
                                    Button("Remove") { set.questions.removeAll { $0.id == id } }
                                        .buttonStyle(.link)
                                }
                            }
                            TextField("What should Verdict decide?", text: $question.prompt, axis: .vertical)
                            Picker("Decision type", selection: $question.kind) {
                                ForEach([DecisionQuestion.Kind.choice, .noul, .score], id: \.self) {
                                    Text($0.displayName).tag($0)
                                }
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                            switch question.kind {
                            case .choice:
                                OrderedLabels(labels: $question.choices, isScore: false)
                            case .score:
                                OrderedLabels(labels: $question.levels, isScore: true)
                            case .noul:
                                Text("Verdict returns the probability of Yes. No is its complement.")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .inputBox()
                    }
                }
                if set.selection == .multiple {
                    Button("Add question", systemImage: "plus") { set.questions.append(DraftQuestion()) }
                        .disabled(set.questions.count >= DraftQuestionSet.limit)
                }
            }
        }
    }
}

private struct OrderedLabels: View {
    @Binding var labels: [DraftQuestion.Label]
    let isScore: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: DashboardMetrics.tight) {
            Text(isScore ? "Rubric · lowest to highest" : "Choices · select one")
                .font(.caption).foregroundStyle(.secondary)
            ForEach($labels) { $label in
                let id = label.id
                HStack {
                    if isScore, let index = labels.firstIndex(where: { $0.id == label.id }) {
                        Text(index, format: .number).monospacedDigit()
                    }
                    TextField(isScore ? "Level" : "Choice", text: $label.text)
                    Button {
                        labels.removeAll { $0.id == id }
                    } label: { Image(systemName: "minus.circle") }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(isScore ? "Remove level" : "Remove choice")
                    .disabled(labels.count <= 2)
                }
            }
            Button(isScore ? "Add level" : "Add choice", systemImage: "plus") {
                labels.append(.init(""))
            }
            .buttonStyle(.link)
            .disabled(labels.count >= DraftQuestion.labelLimit)
        }
    }
}

private extension DecisionQuestion.Kind {
    var displayName: String {
        switch self {
        case .choice: "Choice"
        case .noul: "Boolean"
        case .score: "Score"
        }
    }
}
