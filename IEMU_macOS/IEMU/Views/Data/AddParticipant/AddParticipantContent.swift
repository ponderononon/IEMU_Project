//
//  AddParticipantContent.swift
//  Bounce Companion
//
//  Created by Moose  on 20.03.26.
//

import SwiftUI

struct AddParticipantContent: View {
    @Environment(\.dismiss) private var dismiss

    let onSave: (String) async -> Void

    @State private var name = ""
    @State private var isSaving = false
    
    private var trimmedName: String {
            name.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        private var isReservedName: Bool {
            trimmedName.compare(Participant.calibrationName, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
        }

        private var canSave: Bool {
            !trimmedName.isEmpty && !isReservedName && !isSaving
        }

    var body: some View {
            VStack(alignment: .leading, spacing: 8) {
                header

                VStack(alignment: .leading, spacing: 8) {
                    CapsuleTextField(title: "Participant name", text: $name)

                    if isReservedName {
                        Text("“\(Participant.calibrationName)” is reserved and can’t be used.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 4)
                    }
                }
                .padding(.bottom, 20)

                HStack {
                    Spacer()

                    CapsuleButton(title: "Save", isLoading: isSaving) {
                        Task {
                            guard canSave else { return }
                            isSaving = true
                            await onSave(trimmedName)
                            isSaving = false
                            name = ""
                        }
                    }
                    .disabled(!canSave)
                    .keyboardShortcut(.defaultAction)
                }
            }
            .padding(24)
            .frame(minWidth: 360)
        }
   /* var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header

            VStack(alignment: .leading, spacing: 8) {

                CapsuleTextField(title: "Participant name", text: $name)
                //TextField("Participant name", text: $name)
                  //  .textFieldStyle(.roundedBorder)
            }
            .padding(.bottom, 20)

            HStack {
                Spacer()

                CapsuleButton(title: "Save", isLoading: isSaving) {
                    Task {
                        isSaving = true
                        await onSave(name)
                        isSaving = false
                        name = ""
                    }
                }
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSaving)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(minWidth: 360)
    }*/
    
    private var header: some View {
        HStack {
            Text("Add Participant")
                .font(.title)
                .fontWeight(.bold)

            Spacer()

            dismissButton
        }
        .padding(.top, 4)
    }
    
    private var dismissButton: some View {
        Button {
            dismiss()
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 14, weight: .semibold))
                .frame(width: 36, height: 36)
                .glassEffect(.regular.interactive(), in: .circle)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, 12)
    }
}

struct CapsuleTextField: View {
    let title: String
    @Binding var text: String
    
    private var isEffectivelyEmpty: Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    
    private var cornerRadius: CGFloat {
            isEffectivelyEmpty ? 50 : 12
        }

    var body: some View {
        TextField(title, text: $text)
            .textFieldStyle(.plain)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
                    .animation(.snappy(duration: 0.25), value: isEffectivelyEmpty)
            }
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(Color.primary.opacity(0.12))
                    .animation(.snappy(duration: 0.25), value: isEffectivelyEmpty)
            }
    }
}
