import SwiftUI
import WebKit

// MARK: - Mermaid Diagram Container

/// Renders a mermaid code block as a visual diagram with a toggle to view raw code.
/// Uses WKWebView + mermaid.js CDN for rendering.
/// NOTE: Requires internet access for the mermaid.js CDN. For offline support,
/// bundle mermaid.min.js as a local resource and load via `Bundle.main.url(forResource:)`.
struct MermaidDiagramContainer: View {
    let code: String
    let isStreaming: Bool

    @State private var showCode = false
    @State private var renderFailed = false
    @State private var codeHover = false
    @State private var isCopied = false
    @State private var copyHover = false

    var body: some View {
        if isStreaming {
            CodeBlockView(language: "mermaid", code: code)
        } else {
            diagramContainer
        }
    }

    private var diagramContainer: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerBar
            Rectangle().fill(JarvisColors.separator).frame(height: 0.5)
            contentArea
        }
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(JarvisColors.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(.cyan.opacity(0.12), lineWidth: 0.5)
                )
        )
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack {
            HStack(spacing: 5) {
                Circle()
                    .fill(.cyan.opacity(0.7))
                    .frame(width: 6, height: 6)
                Text("mermaid")
                    .font(JarvisTypography.timestamp)
                    .foregroundStyle(JarvisColors.textSecondary)
            }

            Spacer()

            // View Code / View Diagram toggle
            Button {
                withAnimation(JarvisAnimation.micro) { showCode.toggle() }
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: showCode ? "diagram" : "chevron.left.forwardslash.chevron.right")
                        .font(JarvisTypography.micro)
                    Text(showCode ? "Diagram" : "Code")
                        .font(JarvisTypography.captionMedium)
                }
                .foregroundStyle(codeHover ? JarvisColors.textSecondary : JarvisColors.textTertiary)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(Capsule().fill(JarvisColors.border.opacity(codeHover ? 1 : 0)))
            }
            .buttonStyle(.plain)
            .onHover { codeHover = $0 }
            .animation(JarvisAnimation.micro, value: codeHover)

            // Copy button
            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(code, forType: .string)
                withAnimation(JarvisAnimation.micro) { isCopied = true }
                Task {
                    try? await Task.sleep(for: .seconds(1.5))
                    withAnimation(JarvisAnimation.micro) { isCopied = false }
                }
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                        .font(JarvisTypography.micro)
                        .contentTransition(.symbolEffect(.replace))
                    Text(isCopied ? "Copied!" : "Copy")
                        .font(JarvisTypography.captionMedium)
                }
                .foregroundStyle(isCopied ? JarvisColors.success.opacity(0.8) : .white.opacity(copyHover ? 0.7 : 0.4))
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(Capsule().fill(JarvisColors.border.opacity(copyHover ? 1 : 0)))
            }
            .buttonStyle(.plain)
            .onHover { copyHover = $0 }
            .animation(JarvisAnimation.micro, value: copyHover)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(
            LinearGradient(
                colors: [.cyan.opacity(0.06), .clear],
                startPoint: .leading,
                endPoint: .trailing
            )
        )
    }

    // MARK: - Content

    @ViewBuilder
    private var contentArea: some View {
        if showCode || renderFailed {
            codeView
        } else {
            MermaidWebView(mermaidCode: code, renderFailed: $renderFailed)
                .frame(maxWidth: .infinity)
                .frame(height: 300)
                .clipped()
        }
    }

    private var codeView: some View {
        VStack(alignment: .leading, spacing: 0) {
            if renderFailed {
                HStack(spacing: 4) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(JarvisTypography.micro)
                        .foregroundStyle(JarvisColors.warning.opacity(0.8))
                    Text("Diagram failed to render — showing raw code")
                        .font(JarvisTypography.smallCaption)
                        .foregroundStyle(JarvisColors.warning.opacity(0.6))
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                Text(SyntaxHighlighter.highlight(code, language: "mermaid"))
                    .font(JarvisTypography.toolName)
                    .textSelection(.enabled)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
            }
        }
    }
}

// MARK: - WKWebView Wrapper

/// Renders mermaid diagram code as a visual SVG using WKWebView and the mermaid.js library.
/// NOTE: Requires internet for CDN. Bundle mermaid.min.js locally for offline use.
struct MermaidWebView: NSViewRepresentable {
    let mermaidCode: String
    @Binding var renderFailed: Bool

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        let controller = WKUserContentController()
        controller.add(context.coordinator, name: "mermaidError")
        config.userContentController = controller

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.setValue(false, forKey: "drawsBackground")
        webView.navigationDelegate = context.coordinator
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        context.coordinator.renderFailed = $renderFailed
        let html = Self.buildHTML(mermaidCode: mermaidCode)
        webView.loadHTMLString(html, baseURL: nil)
    }

    func makeCoordinator() -> Coordinator { Coordinator(renderFailed: $renderFailed) }

    /// Escape content for safe embedding inside HTML `<pre>` tags.
    private static func escapeHTML(_ input: String) -> String {
        input
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&#39;")
    }

    fileprivate static func buildHTML(mermaidCode: String) -> String {
        let escaped = escapeHTML(mermaidCode)
        return """
        <!DOCTYPE html>
        <html>
        <head>
            <meta charset="utf-8">
            <meta name="viewport" content="width=device-width, initial-scale=1">
            <script src="https://cdn.jsdelivr.net/npm/mermaid@11/dist/mermaid.min.js"></script>
            <style>
                body {
                    margin: 0; padding: 8px;
                    background: transparent;
                    display: flex; justify-content: center; align-items: center;
                    min-height: 100vh;
                    overflow: hidden;
                }
                .mermaid {
                    font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", sans-serif;
                }
                .mermaid svg {
                    max-width: 100%;
                    height: auto;
                }
            </style>
        </head>
        <body>
            <pre class="mermaid">
        \(escaped)
            </pre>
            <script>
                mermaid.initialize({
                    startOnLoad: true,
                    theme: 'dark',
                    themeVariables: {
                        darkMode: true,
                        background: 'transparent',
                        primaryColor: '#1a73e8',
                        primaryTextColor: '#e6e6e6',
                        primaryBorderColor: '#333333',
                        lineColor: '#555555',
                        secondaryColor: '#1a1a1a',
                        tertiaryColor: '#0d0d0d',
                        noteBkgColor: '#1a1a1a',
                        noteTextColor: '#e6e6e6',
                        fontFamily: '-apple-system, BlinkMacSystemFont, sans-serif',
                        fontSize: '13px'
                    },
                    securityLevel: 'strict'
                });
                // Report parse errors back to Swift
                mermaid.parseError = function(err, hash) {
                    if (window.webkit && window.webkit.messageHandlers.mermaidError) {
                        window.webkit.messageHandlers.mermaidError.postMessage(
                            String(err)
                        );
                    }
                };
            </script>
        </body>
        </html>
        """
    }

    // MARK: - Coordinator

    class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        var renderFailed: Binding<Bool>

        init(renderFailed: Binding<Bool>) {
            self.renderFailed = renderFailed
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            DispatchQueue.main.async { self.renderFailed.wrappedValue = true }
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            DispatchQueue.main.async { self.renderFailed.wrappedValue = true }
        }

        func userContentController(
            _ userContentController: WKUserContentController,
            didReceive message: WKScriptMessage
        ) {
            if message.name == "mermaidError" {
                DispatchQueue.main.async { self.renderFailed.wrappedValue = true }
            }
        }
    }
}
