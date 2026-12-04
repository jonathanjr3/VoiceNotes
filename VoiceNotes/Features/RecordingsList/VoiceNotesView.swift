//
//  VoiceNotesView.swift
//  VoiceNotes
//
//  Created by Jonathan Rajya on 07/07/2025.
//

import SwiftData
import SwiftUI

struct VoiceNotesView: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable private var audioRecorder = AudioRecorder.shared
    
    @State private var permissionsManager = PermissionsManager()
    @State private var searchText = ""
    @State private var isShowingRecordingView = false
    @State private var isShowingSettingsView = false
    @State private var editMode: EditMode = .inactive
    @State private var isShowingDateFilter = false
    @State private var filterDate: Date?
    
    var body: some View {
        NavigationStack {
            VStack {
                if !permissionsManager.canRecord {
                    PermissionsNoticeView()
                } else {
                    RecordingsListView(searchText: searchText, filterDate: filterDate)
                        .environment(\.editMode, $editMode)
                }
                
                Spacer()
                
                if !editMode.isEditing {
                    Button(action: {
                        isShowingRecordingView = true
                    }) {
                        Image(systemName: "mic.circle.fill")
                            .font(.system(size: 60))
                            .foregroundStyle(permissionsManager.canRecord ? .red : .gray)
                    }
                    .disabled(!permissionsManager.canRecord)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .padding(.bottom)
                }
            }
            .navigationTitle("Voice Notes")
            .searchable(text: $searchText, prompt: "Search Title and Transcripts")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(editMode.isEditing ? "Done" : "Edit") {
                        withAnimation {
                            editMode = editMode.isEditing ? .inactive : .active
                        }
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("Filter", systemImage: filterDate != nil ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle") {
                        isShowingDateFilter = true
                    }
                    Button("Settings", systemImage: "gear") {
                        isShowingSettingsView = true
                    }
                }
            }
            .task {
                let transcriptionService = TranscriptionService(modelContext: modelContext)
                audioRecorder.setup(modelContext: modelContext, transcriptionService: transcriptionService)
                await permissionsManager.requestPermissions()
                await transcriptionService.prepare()
                await transcriptionService.processPendingRecordings()
            }
            .sheet(isPresented: $isShowingRecordingView) {
                RecordingView()
            }
            .sheet(isPresented: $isShowingSettingsView) {
                SettingsView()
            }
            .sheet(isPresented: $isShowingDateFilter) {
                DateFilterView(filterDate: $filterDate)
                    .presentationDetents([.medium])
            }
            .alert("Error", isPresented: $audioRecorder.showErrorAlert, actions: {
                Button("OK") { }
            }, message: {
                Text(audioRecorder.errorMessage)
            })
        }
    }
}
