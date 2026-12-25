//
//  LibraryView.swift
//  JellyPlayerSwift
//
//  Created by Nikola Ristic on 4/22/25.
//

import SwiftUI

struct LibraryView: View {
    @State private var viewModel = ViewModel()
    @ObservedObject private var networkService = NetworkService.shared
    @ObservedObject private var serverStatusService = ServerStatusService.shared
    
    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(viewModel.options(isLibraryAvailable: serverStatusService.isLibraryAvailable), id: \.id) { option in
                        NavigationLink {
                            option.viewToShow
                        } label: {
                            HStack {
                                Image(systemName: option.iconName)
                                    .frame(minWidth: 30)
                                Headline(option.title)
                                Spacer()
                            }
                        }
                    }
                } header: {
                    if !serverStatusService.isLibraryAvailable {
                        Label("Can't reach server", systemImage: "server.rack")
                    }
                }
            }
            .navigationTitle("Library")
            .playerDestinations(for: .library)
        }
    }
}

#Preview {
    LibraryView()
}
