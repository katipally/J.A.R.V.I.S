import SwiftUI

struct QuickAction: Identifiable, Codable {
    let id: String
    let name: String
    let icon: String
    let description: String
    let category: String
}

struct QuickActionsView: View {
    @State private var searchText = ""
    @State private var actions: [QuickAction] = []
    @State private var selectedAction: QuickAction?
    @State private var isLoading = false

    private var filteredActions: [QuickAction] {
        if searchText.isEmpty { return actions }
        return actions.filter {
            $0.name.localizedCaseInsensitiveContains(searchText) ||
            $0.description.localizedCaseInsensitiveContains(searchText)
        }
    }

    private var groupedActions: [(String, [QuickAction])] {
        Dictionary(grouping: filteredActions, by: \.category)
            .sorted { $0.key < $1.key }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Search bar
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Quick Actions...", text: $searchText)
                    .textFieldStyle(.plain)
                    .font(JarvisTypography.subheadline)
            }
            .padding(12)

            Divider()

            // Action list
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(groupedActions, id: \.0) { category, categoryActions in
                        Text(category)
                            .font(JarvisTypography.footnoteMedium)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 12)
                            .padding(.top, 8)

                        ForEach(categoryActions) { action in
                            QuickActionRow(action: action)
                        }
                    }
                }
            }
        }
        .frame(width: 320, height: 400)
        .task {
            await loadActions()
        }
    }

    private func loadActions() async {
        guard let url = URL(string: "http://127.0.0.1:8008/quick-actions/") else { return }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            struct Response: Codable { let actions: [QuickAction] }
            let response = try JSONDecoder().decode(Response.self, from: data)
            actions = response.actions
        } catch {
            // Fallback defaults when backend is unavailable
            actions = [
                QuickAction(id: "calculate", name: "Calculate", icon: "function", description: "Quick math", category: "Utilities"),
                QuickAction(id: "define", name: "Define", icon: "book", description: "Word definition", category: "Knowledge"),
                QuickAction(id: "translate", name: "Translate", icon: "globe", description: "Translate text", category: "Knowledge"),
            ]
        }
    }
}

struct QuickActionRow: View {
    let action: QuickAction

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: action.icon)
                .font(JarvisTypography.subheadline)
                .frame(width: 24)
                .foregroundStyle(JarvisColors.accent)

            VStack(alignment: .leading, spacing: 2) {
                Text(action.name)
                    .font(JarvisTypography.bodyLargeMedium)
                Text(action.description)
                    .font(JarvisTypography.footnote)
                    .foregroundStyle(.secondary)
            }

            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .contentShape(Rectangle())
    }
}
