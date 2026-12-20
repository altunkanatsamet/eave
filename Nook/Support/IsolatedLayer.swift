import AppKit
import SwiftUI

/// Sürekli hareket eden bir görünümü (canlı kaplama, süs) kendi katmanında çizer.
///
/// SwiftUI bir pencerenin içeriğini tek katmanda çizer: küçük bir süs bile kıpırdasa çentikteki
/// bütün yazılar, ikonlar ve butonlar her karede yeniden çizilir. Ayrı bir NSHostingView içine
/// alınan görünüm değiştiğinde sadece kendi katmanı çizilir, gerisi olduğu gibi kalır.
/// Fare olaylarını almaz; tıklamalar alttaki içeriğe geçer.
struct IsolatedLayer<Content: View>: View {
    let content: Content
    /// Verilirse katmanın yüksekliği budur (sarkan süsler). Verilmezse verilen alanı doldurur (kaplama).
    var height: CGFloat?
    init(height: CGFloat? = nil, @ViewBuilder _ content: () -> Content) {
        self.height = height
        self.content = content()
    }

    var body: some View {
        // ImageRenderer AppKit görünümlerini çizemediği için anlık görüntüde doğrudan çizilir.
        if NotchRootView.snapshotMode { content } else { Rep(content: content, height: height) }
    }

    private struct Rep: NSViewRepresentable {
        let content: Content
        let height: CGFloat?
        func sizeThatFits(_ proposal: ProposedViewSize, nsView: PassthroughHostingView<Content>, context: Context) -> CGSize? {
            CGSize(width: proposal.width ?? 10, height: height ?? proposal.height ?? 10)
        }
        func makeNSView(context: Context) -> PassthroughHostingView<Content> {
            let v = PassthroughHostingView(rootView: content)
            v.sizingOptions = []
            return v
        }
        func updateNSView(_ v: PassthroughHostingView<Content>, context: Context) { v.rootView = content }
    }
}

final class PassthroughHostingView<Content: View>: NSHostingView<Content> {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override var acceptsFirstResponder: Bool { false }
    required init(rootView: Content) { super.init(rootView: rootView) }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
}

extension View {
    /// Taşan çizimler (sallanan boncuk, düşen damla) kırpılmasın diye katmanı kenarlardan genişletir.
    func isolated(margin: EdgeInsets, height: CGFloat? = nil) -> some View {
        IsolatedLayer(height: height.map { $0 + margin.top + margin.bottom }) { self.padding(margin) }.padding(EdgeInsets(top: -margin.top, leading: -margin.leading,
                                                                  bottom: -margin.bottom, trailing: -margin.trailing))
    }
}
