import AppKit
import SwiftUI

/// Standard breadcrumb path control below the input capsule.
/// Shows `Home › Desktop › Projects › MyApp` with clickable segments.
struct BreadcrumbPathControl: View {
    let path: String
    var onChangePath: (() -> Void)?

    private var segments: [(name: String, fullPath: String)] {
        let components = path.split(separator: "/").map(String.init)
        var result: [(name: String, fullPath: String)] = []
        for (i, component) in components.enumerated() {
            let full = "/" + components[0...i].joined(separator: "/")
            let display: String
            if i == 0 && component == "Users" {
                continue
            } else if i == 1 {
                display = "~"
            } else {
                display = component
            }
            result.append((name: display, fullPath: full))
        }
        // Simplify: show last 3 segments max for compactness
        if result.count > 3 {
            result = [result[0]] + Array(result.suffix(2))
        }
        return result
    }

    var body: some View {
        HStack(spacing: 2) {
            Image(systemName: "folder.fill")
                .font(.system(size: 9))
                .foregroundStyle(JarvisColors.textTertiary)

            ForEach(Array(segments.enumerated()), id: \.offset) { index, segment in
                if index > 0 {
                    Text("›")
                        .font(.system(size: 10))
                        .foregroundStyle(JarvisColors.textTertiary.opacity(0.5))
                }
                Button {
                    revealInFinder(path: segment.fullPath)
                } label: {
                    Text(segment.name)
                        .font(.system(size: 10, weight: index == segments.count - 1 ? .medium : .regular))
                        .foregroundStyle(
                            index == segments.count - 1
                                ? JarvisColors.textSecondary
                                : JarvisColors.textTertiary
                        )
                }
                .buttonStyle(.plain)
                .onHover { hovering in
                    if hovering {
                        NSCursor.pointingHand.push()
                    } else {
                        NSCursor.pop()
                    }
                }
            }

            Spacer()

            // Change directory button
            if let onChange = onChangePath {
                Button {
                    onChange()
                } label: {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 9))
                        .foregroundStyle(JarvisColors.textTertiary)
                }
                .buttonStyle(.plain)
                .help("Change directory")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 3)
    }

    private func revealInFinder(path: String) {
        NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: path)
    }
}
