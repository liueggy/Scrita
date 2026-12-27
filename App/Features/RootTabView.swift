import SwiftUI

struct RootTabView: View {
    @Environment(ScritaStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        @Bindable var store = store
        let accent = store.accentColor(isDark: colorScheme == .dark)

        TabView(selection: $store.selectedTab) {
            WidgetsListView()
                .tabItem {
                    Label("组件", systemImage: "square.grid.2x2")
                }
                .tag(0)

            TemplatesView()
                .tabItem {
                    Label("模板", systemImage: "square.stack.3d.up")
                }
                .tag(1)

            ToolkitView()
                .tabItem {
                    Label("工具", systemImage: "wrench.and.screwdriver")
                }
                .tag(2)

            SettingsView()
                .tabItem {
                    Label("设置", systemImage: "gearshape")
                }
                .tag(3)
        }
        .tint(accent)
    }
}
