import SwiftUI

struct HomeContentView: View {
    @EnvironmentObject private var content: ContentStore
    @EnvironmentObject private var account: AccountStore
    @EnvironmentObject private var routes: AppRoutes
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack { Text("睡眠学堂").font(.title3.bold()); Spacer(); Button { routes.receive("classroom") } label: { Image(systemName: "arrow.up.right").frame(width: 44, height: 44) }.accessibilityLabel("打开课堂") }
            if let daily = content.daily() {
                NavigationLink { ClassroomDetailView(item: daily) } label: {
                    HStack(spacing: 14) {
                        ContentCover(name: daily.cover).frame(width: 84)
                        VStack(alignment: .leading, spacing: 5) { Text("今日阅读").font(.caption).foregroundStyle(SleepPalette.teal); Text(daily.title).font(.headline).foregroundStyle(.primary).lineLimit(3) }
                        Spacer(minLength: 0)
                    }
                }.buttonStyle(GrovePressStyle())
            }
            if let course = content.courses.first(where: \.featured) {
                NavigationLink { ClassroomDetailView(item: course) } label: {
                    VStack(alignment: .leading, spacing: 12) {
                        ContentCover(name: course.cover, ratio: 2.4)
                        HStack {
                            Label("推荐课程", systemImage: "play.circle.fill").font(.caption).foregroundStyle(GroveColor.coral.tint)
                            Spacer(); Image(systemName: "arrow.up.right")
                        }
                        Text(course.readerTitle).font(.system(.title3, design: .rounded, weight: .semibold)).foregroundStyle(SleepPalette.ink)
                    }.padding(.vertical, 8)
                }.buttonStyle(GrovePressStyle())
            }
        }.task { await content.refresh(client: account.client) }
    }
}
