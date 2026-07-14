import SwiftUI
import UserNotifications
import Combine

// シンプルなDatePickerを使用した所要時間設定
struct DurationPicker: View {
    @Binding var selection: Int
    let label: String
    
    @State private var selectedDate: Date
    
    init(selection: Binding<Int>, label: String) {
        self._selection = selection
        self.label = label
        
        // 初期値を設定
        let calendar = Calendar.current
        let hours = selection.wrappedValue / 60
        let minutes = selection.wrappedValue % 60
        self._selectedDate = State(initialValue: calendar.date(bySettingHour: hours, minute: minutes, second: 0, of: Date()) ?? Date())
    }
    
    var body: some View {
        HStack(spacing: 8) {
            DatePicker(label, selection: $selectedDate, displayedComponents: .hourAndMinute)
                .datePickerStyle(WheelDatePickerStyle())
                .frame(width: 120, height: 80)
                .clipped()
                .onChange(of: selectedDate) { newDate in
                    let calendar = Calendar.current
                    let components = calendar.dateComponents([.hour, .minute], from: newDate)
                    let hours = components.hour ?? 0
                    let minutes = components.minute ?? 0
                    selection = hours * 60 + minutes
                }
            
            Text(label)
                .font(.custom("Poppins-Medium", size: 16))
                .foregroundColor(Color(hex: "2A0800"))
        }
        .onChange(of: selection) { newValue in
            let calendar = Calendar.current
            let hours = newValue / 60
            let minutes = newValue % 60
            let newDate = calendar.date(bySettingHour: hours, minute: minutes, second: 0, of: Date()) ?? Date()
            if selectedDate != newDate {
                selectedDate = newDate
            }
        }
    }
}

enum ScheduleDestination: Hashable {
    case scheduleList(Date)
}

// 今週のToDoデータモデル
struct WeeklyTodo: Identifiable, Codable {
    let id = UUID()
    var title: String
    var duration: Int // 所要時間（分）
    var isCompleted: Bool
    var isTop3: Bool
    var priority: Int // 1-3 for top3, 0 for others
    var createdAt: Date
    
    init(title: String, duration: Int = 30, isCompleted: Bool = false, isTop3: Bool = false, priority: Int = 0) {
        self.title = title
        self.duration = duration
        self.isCompleted = isCompleted
        self.isTop3 = isTop3
        self.priority = priority
        self.createdAt = Date()
    }
}

// 今週のToDo管理クラス
class WeeklyTodoManager: ObservableObject {
    static let shared = WeeklyTodoManager()
    
    @Published var todos: [WeeklyTodo] = []
    @Published var weekStartDay: Int = 1 // 0=日曜日, 1=月曜日, 2=火曜日, ..., 6=土曜日
    
    private init() {
        loadTodos()
        loadWeekStartDay()
    }
    
    func addTodo(_ title: String, duration: Int = 30) {
        let todo = WeeklyTodo(title: title, duration: duration)
        todos.append(todo)
        saveTodos()
    }
    
    func toggleTodo(_ todo: WeeklyTodo) {
        if let index = todos.firstIndex(where: { $0.id == todo.id }) {
            todos[index].isCompleted.toggle()
            saveTodos()
        }
    }
    
    func setTop3(_ todo: WeeklyTodo, priority: Int) {
        // 同じ優先度の既存のTop3をクリア
        for i in 0..<todos.count {
            if todos[i].isTop3 && todos[i].priority == priority {
                todos[i].isTop3 = false
                todos[i].priority = 0
            }
        }
        
        // 新しいTop3を設定
        if let index = todos.firstIndex(where: { $0.id == todo.id }) {
            todos[index].isTop3 = true
            todos[index].priority = priority
        }
        saveTodos()
    }
    
    func removeTop3(_ todo: WeeklyTodo) {
        if let index = todos.firstIndex(where: { $0.id == todo.id }) {
            todos[index].isTop3 = false
            todos[index].priority = 0
            saveTodos()
        }
    }
    
    func deleteTodo(_ todo: WeeklyTodo) {
        todos.removeAll { $0.id == todo.id }
        saveTodos()
    }
    
    // 今週の期間内のTodoのみを取得
    func getTop3Todos() -> [WeeklyTodo] {
        let currentWeekTodos = getCurrentWeekTodos()
        return currentWeekTodos.filter { $0.isTop3 }.sorted { $0.priority < $1.priority }
    }
    
    // 今週の期間内のTodoのみを取得
    func getRegularTodos() -> [WeeklyTodo] {
        let currentWeekTodos = getCurrentWeekTodos()
        return currentWeekTodos.filter { !$0.isTop3 }
    }
    
    // 今週の期間内のTodoを取得
    private func getCurrentWeekTodos() -> [WeeklyTodo] {
        let weekRange = getCurrentWeekRange()
        return todos.filter { todo in
            // 作成日が今週の期間内にあるTodoのみを返す
            return todo.createdAt >= weekRange.start && todo.createdAt <= weekRange.end
        }
    }
    
    // 過去のTodoを取得（今週以外の期間のTodo）
    func getPastTodos() -> [WeeklyTodo] {
        let weekRange = getCurrentWeekRange()
        return todos.filter { todo in
            // 作成日が今週の期間外にあるTodoを返す
            return todo.createdAt < weekRange.start || todo.createdAt > weekRange.end
        }.sorted { $0.createdAt > $1.createdAt } // 新しい順にソート
    }
    
    // 過去のTodoから新しいTodoを作成
    func createTodoFromPast(_ pastTodo: WeeklyTodo) {
        let newTodo = WeeklyTodo(
            title: pastTodo.title,
            duration: pastTodo.duration,
            isCompleted: false,
            isTop3: false,
            priority: 0
        )
        todos.append(newTodo)
        saveTodos()
    }
    
    private func saveTodos() {
        if let data = try? JSONEncoder().encode(todos) {
            UserDefaults.standard.set(data, forKey: "weeklyTodos")
        }
    }
    
    private func loadTodos() {
        if let data = UserDefaults.standard.data(forKey: "weeklyTodos") {
            if let decoded = try? JSONDecoder().decode([WeeklyTodo].self, from: data) {
                todos = decoded
            }
        }
    }
    
    private func loadWeekStartDay() {
        weekStartDay = UserDefaults.standard.integer(forKey: "weekStartDay")
        if weekStartDay == 0 && !UserDefaults.standard.bool(forKey: "weekStartDaySet") {
            weekStartDay = 1 // デフォルトは月曜日
        }
    }
    
    func setWeekStartDay(_ day: Int) {
        weekStartDay = day
        UserDefaults.standard.set(day, forKey: "weekStartDay")
        UserDefaults.standard.set(true, forKey: "weekStartDaySet")
    }
    
    func getCurrentWeekRange() -> (start: Date, end: Date) {
        let calendar = Calendar.current
        let today = Date()
        
        // 今日の曜日を取得（0=日曜日, 1=月曜日, ..., 6=土曜日）
        let todayWeekday = calendar.component(.weekday, from: today) - 1
        
        // 今週の開始日までの日数を計算
        let daysToSubtract = (todayWeekday - weekStartDay + 7) % 7
        
        // 今週の開始日を計算
        let weekStart = calendar.date(byAdding: .day, value: -daysToSubtract, to: today) ?? today
        let weekStartOfDay = calendar.startOfDay(for: weekStart)
        
        // 今週の終了日を計算（開始日から6日後）
        let weekEnd = calendar.date(byAdding: .day, value: 6, to: weekStartOfDay) ?? today
        let weekEndOfDay = calendar.startOfDay(for: weekEnd)
        
        return (weekStartOfDay, weekEndOfDay)
    }
    
    func isInCurrentWeek(_ date: Date) -> Bool {
        let weekRange = getCurrentWeekRange()
        return date >= weekRange.start && date <= weekRange.end
    }
}

// 通知タイミング設定
enum NotificationTiming: String, CaseIterable, Identifiable, Codable {
    case atTime      = "atTime"
    case minutes5    = "minutes5"
    case minutes10   = "minutes10"
    case off         = "off"
    var id: String { rawValue }
    var title: String {
        switch self {
        case .atTime: return "開始時間ちょうど"
        case .minutes5: return "5分前"
        case .minutes10: return "10分前"
        case .off: return "通知オフ"
        }
    }
    var offsetMinutes: Int? {
        switch self {
        case .atTime: return 0
        case .minutes5: return 5
        case .minutes10: return 10
        case .off: return nil
        }
    }
}

// 通知管理クラス
class NotificationManager {
    static let shared = NotificationManager()
    private init() {}
    
    func requestAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
            if let error = error {
                print("通知許可エラー: \(error)")
            } else {
                print("通知許可状態: \(granted ? "許可" : "不許可")")
                self.checkNotificationSettings()
            }
        }
    }
    
    func checkNotificationSettings() {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            print("\n=== 通知設定の詳細確認 ===")
            print("- 認証状態: \(settings.authorizationStatus.rawValue)")
            print("- 通知センター: \(settings.notificationCenterSetting.rawValue)")
            print("- ロック画面: \(settings.lockScreenSetting.rawValue)")
            print("- バナー: \(settings.alertSetting.rawValue)")
            print("- サウンド: \(settings.soundSetting.rawValue)")
            print("- バッジ: \(settings.badgeSetting.rawValue)")
        }
    }
    
    func scheduleTaskNotification(schedule: Schedule) {
        let content = UNMutableNotificationContent()
        content.title = "予定: \(schedule.title)"
        content.body = "\(schedule.duration)分  \(schedule.memo)"
        content.sound = .default
        content.threadIdentifier = schedule.id.uuidString
        content.categoryIdentifier = "SCHEDULE_CATEGORY"
        
        // 通知にカスタムデータを追加
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd"
        content.userInfo = [
            "scheduleDate": dateFormatter.string(from: schedule.time),
            "scheduleId": schedule.id.uuidString
        ]
        
        if let alt = schedule.alternativeTask {
            content.body += "\n代替: \(alt.title) (\(alt.duration)分)"
            if !alt.memo.isEmpty {
                content.body += "\nメモ: \(alt.memo)"
            }
        }

        let completeAction = UNNotificationAction(
            identifier: "COMPLETE_ACTION",
            title: "完了",
            options: .foreground
        )
        let delayAction = UNNotificationAction(
            identifier: "DELAY_ACTION",
            title: "遅延",
            options: .foreground
        )
        let category = UNNotificationCategory(
            identifier: "SCHEDULE_CATEGORY",
            actions: [completeAction, delayAction],
            intentIdentifiers: [],
            options: [.customDismissAction]
        )
        UNUserNotificationCenter.current().setNotificationCategories([category])

        // 通知タイミングを反映
        let calendar = Calendar.current
        let timingRaw = UserDefaults.standard.string(forKey: "notificationTiming") ?? NotificationTiming.atTime.rawValue
        let timing = NotificationTiming(rawValue: timingRaw) ?? .atTime
        if timing == .off {
            return
        }
        let baseTime = schedule.time
        let triggerDate = calendar.date(byAdding: .minute, value: -(timing.offsetMinutes ?? 0), to: baseTime) ?? baseTime
        // 過去はスキップ
        if triggerDate < Date() {
            return
        }
        let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: triggerDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        let request = UNNotificationRequest(identifier: schedule.id.uuidString, content: content, trigger: trigger)

        let timeFormatter = DateFormatter()
        timeFormatter.dateFormat = "yyyy-MM-dd HH:mm"
        timeFormatter.timeZone = TimeZone(identifier: "Asia/Tokyo")
        let jstTime = timeFormatter.string(from: triggerDate)
        
        UNUserNotificationCenter.current().add(request) { error in
            if let error = error {
                print("通知登録エラー: \(error)")
            } else {
                print("通知登録成功: \(schedule.title) at \(jstTime) (JST)")
                self.checkNotificationSettings()
            }
        }
    }
    
    func removeTaskNotification(schedule: Schedule) {
        let id = schedule.id.uuidString
        let center = UNUserNotificationCenter.current()
        // まずはidentifier一致で削除
        center.removePendingNotificationRequests(withIdentifiers: [id])
        center.removeDeliveredNotifications(withIdentifiers: [id])
        // 念のため、userInfo.scheduleId や threadIdentifier が一致する通知も削除
        center.getPendingNotificationRequests { requests in
            let extraIds = requests.compactMap { request -> String? in
                if let sid = request.content.userInfo["scheduleId"] as? String, sid == id {
                    return request.identifier
                }
                if request.content.threadIdentifier == id {
                    return request.identifier
                }
                return nil
            }
            if !extraIds.isEmpty {
                center.removePendingNotificationRequests(withIdentifiers: extraIds)
                print("通知削除(追加 pending): ids=\(extraIds)")
            }
        }
        center.getDeliveredNotifications { notifications in
            let deliveredIds = notifications.compactMap { noti -> String? in
                if let sid = noti.request.content.userInfo["scheduleId"] as? String, sid == id {
                    return noti.request.identifier
                }
                if noti.request.content.threadIdentifier == id {
                    return noti.request.identifier
                }
                return nil
            }
            if !deliveredIds.isEmpty {
                center.removeDeliveredNotifications(withIdentifiers: deliveredIds)
                print("通知削除(追加 delivered): ids=\(deliveredIds)")
            }
        }
        print("通知削除: id=\(id) (pending & delivered)")
    }
    
    func sendTestNotification() {
        print("\n=== テスト通知の送信開始 ===")
        
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            print("通知設定の現在の状態:")
            print("- 認証状態: \(settings.authorizationStatus.rawValue)")
            print("- 通知センター: \(settings.notificationCenterSetting.rawValue)")
            print("- ロック画面: \(settings.lockScreenSetting.rawValue)")
            print("- バナー: \(settings.alertSetting.rawValue)")
            print("- サウンド: \(settings.soundSetting.rawValue)")
            print("- バッジ: \(settings.badgeSetting.rawValue)")
            
            if settings.authorizationStatus != .authorized {
                print("通知が許可されていません。許可を要求します。")
                self.requestAuthorization()
                return
            }
            
            let content = UNMutableNotificationContent()
            content.title = "テスト通知"
            content.body = "これはテスト通知です。"
            content.sound = .default
            content.badge = 1
            content.categoryIdentifier = "TEST_CATEGORY"
            content.threadIdentifier = "TEST_THREAD"
            content.targetContentIdentifier = "TEST_TARGET"
            
            let testAction = UNNotificationAction(
                identifier: "TEST_ACTION",
                title: "テストアクション",
                options: [.foreground, .authenticationRequired]
            )
            let category = UNNotificationCategory(
                identifier: "TEST_CATEGORY",
                actions: [testAction],
                intentIdentifiers: [],
                options: [.customDismissAction, .hiddenPreviewsShowTitle]
            )
            UNUserNotificationCenter.current().setNotificationCategories([category])
            
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
            let request = UNNotificationRequest(
                identifier: "test-notification-\(Date().timeIntervalSince1970)",
                content: content,
                trigger: trigger
            )
            
            print("\n通知を登録します:")
            print("- タイトル: \(content.title)")
            print("- 本文: \(content.body)")
            print("- 送信予定時刻: \(Date().addingTimeInterval(1))")
            print("- スレッドID: \(content.threadIdentifier)")
            print("- カテゴリ: \(content.categoryIdentifier)")
            
            UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
            UNUserNotificationCenter.current().removeAllDeliveredNotifications()
            
            UNUserNotificationCenter.current().add(request) { error in
                if let error = error {
                    print("テスト通知登録エラー: \(error)")
                } else {
                    print("テスト通知の登録に成功しました")
                    
                    UNUserNotificationCenter.current().getPendingNotificationRequests { requests in
                        print("\n現在登録されている通知:")
                        for request in requests {
                            if let trigger = request.trigger as? UNTimeIntervalNotificationTrigger {
                                let nextTriggerDate = trigger.nextTriggerDate()
                                print("- \(request.content.title) at \(nextTriggerDate?.description ?? "不明")")
                                print("  スレッドID: \(request.content.threadIdentifier)")
                                print("  カテゴリ: \(request.content.categoryIdentifier)")
                            }
                        }
                    }
                    
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                        UNUserNotificationCenter.current().getNotificationSettings { settings in
                            print("\n通知設定の最終確認:")
                            print("- 通知センター: \(settings.notificationCenterSetting.rawValue)")
                            print("- ロック画面: \(settings.lockScreenSetting.rawValue)")
                            print("- バナー: \(settings.alertSetting.rawValue)")
                            
                            UNUserNotificationCenter.current().getDeliveredNotifications { notifications in
                                print("\n配信済みの通知:")
                                for notification in notifications {
                                    print("- \(notification.request.content.title)")
                                    print("  配信時刻: \(notification.date)")
                                    print("  スレッドID: \(notification.request.content.threadIdentifier)")
                                    print("  カテゴリ: \(notification.request.content.categoryIdentifier)")
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    
    func checkScheduledNotifications() {
        print("\n=== スケジュールされた通知の確認 ===")
        UNUserNotificationCenter.current().getPendingNotificationRequests { requests in
            print("スケジュールされた通知数: \(requests.count)")
            for request in requests {
                print("- ID: \(request.identifier)")
                print("  タイトル: \(request.content.title)")
                print("  本文: \(request.content.body)")
                print("  カテゴリ: \(request.content.categoryIdentifier)")
                print("  スレッドID: \(request.content.threadIdentifier)")
                
                if let trigger = request.trigger as? UNCalendarNotificationTrigger {
                    let formatter = DateFormatter()
                    formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
                    formatter.timeZone = TimeZone(identifier: "Asia/Tokyo")
                    
                    if let nextTriggerDate = trigger.nextTriggerDate() {
                        print("  次回発火時刻: \(formatter.string(from: nextTriggerDate)) (JST)")
                    } else {
                        print("  次回発火時刻: なし")
                    }
                    
                    print("  日付コンポーネント: \(trigger.dateComponents)")
                } else if let trigger = request.trigger as? UNTimeIntervalNotificationTrigger {
                    print("  時間間隔トリガー: \(trigger.timeInterval)秒後")
                }
                print("---")
            }
        }
    }
}

// タスクの実行状態を表す列挙型
enum TaskStatus: String, Codable, CaseIterable, Identifiable {
    case completed = "完了"
    case delayed = "遅延"
    case failed = "失敗"
    case notStarted = "未実行"
    
    var id: String { self.rawValue }
    var points: Double {
        switch self {
        case .completed: return 1.0
        case .delayed: return 0.5
        case .failed, .notStarted: return 0.0
        }
    }
    var color: Color {
        switch self {
        case .notStarted: return .gray
        case .completed: return .green
        case .delayed: return .orange
        case .failed: return .red
        }
    }
}

struct Schedule: Identifiable, Codable, Equatable {
    let id: UUID
    var title: String
    var time: Date
    var duration: Int
    var memo: String
    var status: TaskStatus?
    var statusMemo: String
    var pointsEarned: Double
    var alternativeTask: AlternativeTask?
    var color: String
    var actualStartTime: Date?
    var actualEndTime: Date?
    var actualDuration: Int?
    var originalTitle: String?
    var originalDuration: Int?
    var originalColor: String? // 元の色情報を保存
    var isUsingAlternativeTask: Bool
    
    init(title: String, time: Date, duration: Int, memo: String, color: String) {
        self.id = UUID()
        self.title = title
        self.time = time
        self.duration = duration
        self.memo = memo
        self.status = nil
        self.statusMemo = ""
        self.pointsEarned = 0
        self.alternativeTask = nil
        self.color = color.isEmpty ? "#007AFF" : color
        self.actualStartTime = nil
        self.actualEndTime = nil
        self.actualDuration = nil
        self.originalTitle = nil
        self.originalDuration = nil
        self.originalColor = nil
        self.isUsingAlternativeTask = false
        print("[Schedule init] 作成された予定の色: '\(self.color)'")
    }
    
    init(title: String, time: Date, memo: String, color: String) {
        self.id = UUID()
        self.title = title
        self.time = time
        self.duration = 30
        self.memo = memo
        self.status = nil
        self.statusMemo = ""
        self.pointsEarned = 0
        self.alternativeTask = nil
        self.color = color.isEmpty ? "#007AFF" : color
        self.actualStartTime = nil
        self.actualEndTime = nil
        self.actualDuration = nil
        self.originalTitle = nil
        self.originalDuration = nil
        self.originalColor = nil
        self.isUsingAlternativeTask = false
        print("[Schedule init] 作成された予定の色: '\(self.color)'")
    }
}

struct AlternativeTask: Codable, Equatable {
    var title: String
    var duration: Int
    var memo: String
    var status: TaskStatus
    var statusMemo: String
    var pointsEarned: Double
    var templateId: UUID? // タスクテンプレートから選択した場合のID
    var color: String // 代替タスクの色情報
    
    init(title: String, duration: Int = 30, memo: String = "", templateId: UUID? = nil, color: String = "#007AFF") {
        self.title = title
        self.duration = duration
        self.memo = memo
        self.status = .notStarted
        self.statusMemo = ""
        self.pointsEarned = 0
        self.templateId = templateId
        self.color = color
    }
}

struct TaskTemplate: Identifiable, Codable {
    let id: UUID
    var title: String
    var duration: Int
    var memo: String
    var color: String
    var startTime: Date
    
    init(id: UUID = UUID(), title: String, duration: Int = 30, memo: String = "", color: String = "#CCCCCC", startTime: Date = Date()) {
        self.id = id
        self.title = title
        self.duration = duration
        self.memo = memo
        self.color = color
        self.startTime = startTime
    }
}

// 色の拡張（修正済み）
extension Color {
    init?(hex: String) {
        var hexSanitized = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        hexSanitized = hexSanitized.replacingOccurrences(of: "#", with: "")
        guard hexSanitized.count == 6 else {
            return nil
        }
        var rgb: UInt64 = 0
        guard Scanner(string: hexSanitized).scanHexInt64(&rgb) else {
            return nil
        }
        self.init(
            .sRGB,
            red: Double((rgb & 0xFF0000) >> 16) / 255.0,
            green: Double((rgb & 0x00FF00) >> 8) / 255.0,
            blue: Double(rgb & 0x0000FF) / 255.0,
            opacity: 1.0
        )
    }
    
    func toHexString() -> String {
        #if canImport(UIKit)
        typealias NativeColor = UIColor
        #elseif canImport(AppKit)
        typealias NativeColor = NSColor
        #endif
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard NativeColor(self).getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return "#CCCCCC" }
        let r = Int(red * 255)
        let g = Int(green * 255)
        let b = Int(blue * 255)
        return String(format: "#%02X%02X%02X", r, g, b)
    }
}

// スケジュールテンプレートマネージャー
class ScheduleTemplateManager: ObservableObject {
    static let shared = ScheduleTemplateManager()
    @Published var templates: [TaskTemplate] = []
    
    private let templatesKey = "savedScheduleTemplates"
    
    private init() {
        loadTemplates()
    }
    
    private func loadTemplates() {
        if let data = UserDefaults.standard.data(forKey: templatesKey) {
            if let decodedTemplates = try? JSONDecoder().decode([TaskTemplate].self, from: data) {
                templates = decodedTemplates
            }
        }
    }
    
    private func saveTemplates() {
        if let encodedData = try? JSONEncoder().encode(templates) {
            UserDefaults.standard.set(encodedData, forKey: templatesKey)
        }
    }
    
    func saveTemplate(_ template: TaskTemplate) {
        if let index = templates.firstIndex(where: { $0.id == template.id }) {
            templates[index] = template
        } else {
            templates.append(template)
        }
        saveTemplates()
    }
    
    func deleteTemplate(_ template: TaskTemplate) {
        templates.removeAll { $0.id == template.id }
        saveTemplates()
    }
}

// タスクテンプレートマネージャー
class TaskTemplateManager: ObservableObject {
    static let shared = TaskTemplateManager()
    @Published var templates: [TaskTemplate] = []
    @Published var templateUsageCounts: [UUID: Int] = [:]

    private let templatesKey = "savedTaskTemplates"
    private let usageCountsKey = "templateUsageCounts"

    private init() {
        loadTemplates()
        loadUsageCounts()
    }

    private func loadTemplates() {
        if let data = UserDefaults.standard.data(forKey: templatesKey) {
            if let decodedTemplates = try? JSONDecoder().decode([TaskTemplate].self, from: data) {
                templates = decodedTemplates
            }
        }
    }
    
    private func loadUsageCounts() {
        if let data = UserDefaults.standard.data(forKey: usageCountsKey) {
            if let decodedCounts = try? JSONDecoder().decode([UUID: Int].self, from: data) {
                templateUsageCounts = decodedCounts
            }
        }
    }

    private func saveTemplates() {
        if let encodedData = try? JSONEncoder().encode(templates) {
            UserDefaults.standard.set(encodedData, forKey: templatesKey)
        }
    }
    
    private func saveUsageCounts() {
        if let encodedData = try? JSONEncoder().encode(templateUsageCounts) {
            UserDefaults.standard.set(encodedData, forKey: usageCountsKey)
        }
    }

    func saveTemplate(_ template: TaskTemplate) {
        if let index = templates.firstIndex(where: { $0.id == template.id }) {
            templates[index] = template
        } else {
            templates.append(template)
        }
        saveTemplates()
    }

    func deleteTemplate(_ template: TaskTemplate) {
        templates.removeAll { $0.id == template.id }
        templateUsageCounts.removeValue(forKey: template.id)
        saveTemplates()
        saveUsageCounts()
    }
    
    func deleteTemplate(id: UUID) {
        templates.removeAll { $0.id == id }
        templateUsageCounts.removeValue(forKey: id)
        saveTemplates()
        saveUsageCounts()
    }
    
    func updateTemplate(_ template: TaskTemplate) {
        if let index = templates.firstIndex(where: { $0.id == template.id }) {
            templates[index] = template
            saveTemplates()
        }
    }
    
    // テンプレート使用回数を記録
    func recordTemplateUsage(templateId: UUID) {
        templateUsageCounts[templateId, default: 0] += 1
        saveUsageCounts()
    }
    
    // テンプレートの使用回数を取得
    func getUsageCount(for templateId: UUID) -> Int {
        return templateUsageCounts[templateId] ?? 0
    }
}

// テンプレート分析用の構造体
struct TemplateAnalysis {
    let template: TaskTemplate
    let totalCount: Int
    let completedCount: Int
    let failedCount: Int
    let delayedCount: Int
    let averageStartHour: Double
    let averageDuration: Double
    let successRate: Double
    let failRate: Double
    let delayedRate: Double
    let hourlySuccessRates: [Int: (success: Int, total: Int)]
    let durationSuccessRates: [Int: (success: Int, total: Int)]
    let totalPoints: Double
}

// カテゴリーモデル
struct GoalCategory: Identifiable, Hashable, Codable {
    var id = UUID()
    let name: String
    var isHidden: Bool = false
}

// 目標達成時のご褒美モデル
struct GoalReward: Identifiable, Codable, Equatable, Hashable {
    var id = UUID()
    var description: String
    var taskTemplates: [RewardTaskTemplate]
    
    init(description: String, taskTemplates: [RewardTaskTemplate] = []) {
        self.description = description
        self.taskTemplates = taskTemplates
    }
}

// ご褒美用のタスクテンプレート
struct RewardTaskTemplate: Identifiable, Codable, Equatable, Hashable {
    var id = UUID()
    var templateId: UUID
    var templateTitle: String
    var pointsToEarn: Int
    
    init(templateId: UUID, templateTitle: String, pointsToEarn: Int) {
        self.templateId = templateId
        self.templateTitle = templateTitle
        self.pointsToEarn = pointsToEarn
    }
}

// 目標モデル（categoryId追加）
struct Goal: Identifiable, Codable, Equatable, Hashable {
    var id = UUID()
    var title: String
    var startDate: Date
    var endDate: Date
    var isCompleted: Bool = false
    var memo: String = ""
    var period: Period = .weekly
    var categoryName: String
    var isHidden: Bool = false
    var reward: GoalReward? = nil

    init(id: UUID = UUID(), title: String, startDate: Date, endDate: Date, isCompleted: Bool = false, memo: String = "", period: Period = .weekly, categoryName: String, isHidden: Bool = false, reward: GoalReward? = nil) {
        self.id = id
        self.title = title
        self.startDate = startDate
        self.endDate = endDate
        self.isCompleted = isCompleted
        self.memo = memo
        self.period = period
        self.categoryName = categoryName
        self.isHidden = isHidden
        self.reward = reward
    }

    enum Period: String, CaseIterable, Codable, Identifiable {
        case weekly = "1週間"
        case monthly = "1ヶ月"
        case quarterly = "3ヶ月"
        case yearly = "1年"
        case custom = "指定"
        case allTime = "全期間"
        
        var id: String { self.rawValue }
    }
}

struct RoutineTemplate: Identifiable, Codable {
    let id: UUID
    var title: String
    var tasks: [TaskTemplate]
    // 必要ならメモや色なども追加可能
    init(id: UUID = UUID(), title: String, tasks: [TaskTemplate]) {
        self.id = id
        self.title = title
        self.tasks = tasks
    }
}

struct ContentView: View {
    @State private var allSchedules: [Date: [Schedule]] = [:]
    @StateObject private var scheduleTemplateManager = ScheduleTemplateManager.shared
    @State private var selectedTab = 0
    @State private var notificationPermissionGranted = false
    @State private var showTestNotificationAlert = false
    @State private var showNotificationSettingsAlert = false
    @State private var goalCategories: [GoalCategory] = []
    @State private var goals: [Goal] = []
    @State private var selectedCategory: GoalCategory? = nil
    @State private var navigationPath = NavigationPath()
    @State private var selectedScheduleDate = Date()
    @State private var goalsUpdateTrigger: Int = 0  // CurrentGoalsViewの強制更新用
    private let goalsKey = "savedGoals"
    private let categoriesKey = "savedGoalCategories"
    
    private let allSchedulesKey = "savedAllSchedules"

    init() {
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = UIColor.systemBackground
        UITabBar.appearance().standardAppearance = appearance
        if #available(iOS 15.0, *) {
            UITabBar.appearance().scrollEdgeAppearance = appearance
        }
    }
    
    var body: some View {
        ZStack {
            Color(hex: "D4E1E8")!.ignoresSafeArea()
            TabView(selection: $selectedTab) {
                scheduleTabView
                analysisTabView
                goalsTabView
            }
        }
        .onAppear {
            UNUserNotificationCenter.current().getNotificationSettings { settings in
                DispatchQueue.main.async {
                    notificationPermissionGranted = settings.authorizationStatus == .authorized
                    print("通知許可状態: \(notificationPermissionGranted ? "許可" : "不許可")")
                    if !notificationPermissionGranted {
                        NotificationManager.shared.requestAuthorization()
                    } else {
                        NotificationManager.shared.checkNotificationSettings()
                    }
                }
            }
            loadSchedules()
            loadGoals()
            loadCategories()
            
            // 通知からアプリが開かれたかチェック
            if UserDefaults.standard.bool(forKey: "openScheduleViewFromNotification") {
                // 通知から日付情報を取得
                if let dateString = UserDefaults.standard.string(forKey: "notificationScheduleDate") {
                    let formatter = DateFormatter()
                    formatter.dateFormat = "yyyy-MM-dd"
                    if let date = formatter.date(from: dateString) {
                        selectedScheduleDate = date
                        navigationPath.append(ScheduleDestination.scheduleList(date))
                    }
                }
                
                // 予定タブに切り替え
                selectedTab = 0
                
                // フラグをリセット
                UserDefaults.standard.set(false, forKey: "openScheduleViewFromNotification")
            }
        }
        .onChange(of: allSchedules) { _ in
            saveSchedules()
        }
        .onChange(of: goals) { _ in
            print("DEBUG: ContentView - goals変更検知")
            saveGoals()
            // CurrentGoalsViewを強制的に更新
            goalsUpdateTrigger += 1
            print("DEBUG: ContentView - goalsUpdateTrigger更新: \(goalsUpdateTrigger)")
            DispatchQueue.main.async {
                print("DEBUG: ContentView - goals変更後の遅延処理")
            }
        }
        .onChange(of: goalCategories) { _ in
            saveCategories()
        }
    }
    
    private var scheduleTabView: some View {
        NavigationStack(path: $navigationPath) {
            DatePickerView(
                allSchedules: $allSchedules,
                templates: $scheduleTemplateManager.templates,
                selectedScheduleDate: $selectedScheduleDate,
                navigationPath: $navigationPath
            )
            .navigationDestination(for: ScheduleDestination.self) { destination in
                switch destination {
                case .scheduleList(let date):
                    ScheduleListView(
                        date: date,
                        templates: $scheduleTemplateManager.templates,
                        allSchedules: $allSchedules
                    )
                }
            }
        }
        .tabItem {
            Image(systemName: "calendar")
            Text("予定")
        }
        .tag(0)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(action: { showTestNotificationAlert = true }) {
                    Image(systemName: "bell.badge")
                }
                Button(action: { showNotificationSettingsAlert = true }) {
                    Image(systemName: "gear")
                }
            }
        }
        .alert("テスト通知", isPresented: $showTestNotificationAlert) {
            Button("送信") {
                NotificationManager.shared.sendTestNotification()
            }
            Button("キャンセル", role: .cancel) {}
        } message: {
            Text("5秒後にテスト通知を送信します")
        }
        .alert("通知設定確認", isPresented: $showNotificationSettingsAlert) {
            Button("確認") {
                NotificationManager.shared.checkNotificationSettings()
                NotificationManager.shared.checkScheduledNotifications()
            }
            Button("キャンセル", role: .cancel) {}
        } message: {
            Text("通知設定とスケジュールされた通知を確認します")
        }
    }
    
    private var analysisTabView: some View {
        NavigationStack {
            AnalysisView(allSchedules: $allSchedules, goalCategories: $goalCategories, goals: $goals)
        }
        .tabItem {
            Image(systemName: "chart.bar.xaxis")
            Text("分析")
        }
        .tag(1)
    }
    
    private var goalsTabView: some View {
        NavigationStack {
            CurrentGoalsView(
                goals: $goals,
                goalCategories: $goalCategories,
                allSchedules: $allSchedules,
                onSelectCategory: { cat in selectedCategory = cat },
                goalsUpdateTrigger: goalsUpdateTrigger,
                selectedCategory: $selectedCategory
            )
        }
        .navigationBarTitleDisplayMode(.inline)
        .tabItem {
            Image(systemName: "target")
            Text("目標")
        }
        .tag(2)
    }
    
    private func saveSchedules() {
        if let data = try? JSONEncoder().encode(allSchedules) {
            UserDefaults.standard.set(data, forKey: allSchedulesKey)
        }
    }
    
    private func loadSchedules() {
        if let data = UserDefaults.standard.data(forKey: allSchedulesKey) {
            if let decodedSchedules = try? JSONDecoder().decode([Date: [Schedule]].self, from: data) {
                allSchedules = decodedSchedules
            }
        }
    }

    private func saveGoals() {
        if let data = try? JSONEncoder().encode(goals) {
            UserDefaults.standard.set(data, forKey: "savedGoals")
        }
    }
    private func loadGoals() {
        if let data = UserDefaults.standard.data(forKey: "savedGoals") {
            if let decoded = try? JSONDecoder().decode([Goal].self, from: data) {
                goals = decoded
            }
        }
    }
    private func saveCategories() {
        if let data = try? JSONEncoder().encode(goalCategories) {
            UserDefaults.standard.set(data, forKey: categoriesKey)
        }
    }
    private func loadCategories() {
        if let data = UserDefaults.standard.data(forKey: categoriesKey) {
            if let decoded = try? JSONDecoder().decode([GoalCategory].self, from: data) {
                goalCategories = decoded
            }
        }
    }
    

}

struct DatePickerView: View {
    @State private var selectedYear = Calendar.current.component(.year, from: Date())
    @State private var selectedMonth = Calendar.current.component(.month, from: Date())
    @State private var selectedDay = Calendar.current.component(.day, from: Date())
    @State private var selectedDate = Date()
    @Binding var allSchedules: [Date: [Schedule]]
    @Binding var templates: [TaskTemplate]
    @Binding var selectedScheduleDate: Date
    @Binding var navigationPath: NavigationPath
    @StateObject private var scheduleTemplateManager = ScheduleTemplateManager.shared
    @State private var showTestNotificationAlert = false
    
    let years = Array(2020...2030)
    let months = Array(1...12)
    
    var days: [Int] {
        let dateComponents = DateComponents(year: selectedYear, month: selectedMonth)
        let calendar = Calendar.current
        let range = calendar.range(of: .day, in: .month, for: calendar.date(from: dateComponents)!) ?? 1..<31
        return Array(range)
    }
    
    private func updateSelectedDate() {
        let calendar = Calendar.current
        let components = DateComponents(year: selectedYear, month: selectedMonth, day: selectedDay)
        selectedDate = calendar.date(from: components) ?? Date()
    }
    
    @State private var showSettings = false
    var body: some View {
        ZStack {
            Color(hex: "D4E1E8")!.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    Button(action: { showSettings = true }) {
                        Image(systemName: "gearshape")
                            .font(.system(size: 26, weight: .bold))
                            .foregroundColor(Color(hex: "2A0800")!)
                    }
                    .padding(.trailing, 8)
                }
                .padding(.top, 18)

                // 年月日Picker 横並びカード風
                HStack(spacing: 12) {
                    // 年
                    Menu {
                        ForEach(years, id: \.self) { value in
                            Button(String(format: "%d年", value)) { 
                                selectedYear = value
                                updateSelectedDate()
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(String(format: "%d", selectedYear))
                                .font(.system(size: 15, weight: .bold))
                            Text("年")
                                .font(.system(size: 18, weight: .bold))
                            Image(systemName: "chevron.down")
                        }
                        .foregroundColor(Color(hex: "2A0800")!)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity)
                        .background(Color.white)
                        .cornerRadius(16)
                        .shadow(color: Color.black.opacity(0.1), radius: 4, x: 0, y: 2)
                    }

                    // 月
                    Menu {
                        ForEach(months, id: \.self) { value in
                            Button(String(format: "%d月", value)) { 
                                selectedMonth = value
                                updateSelectedDate()
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(String(format: "%d月", selectedMonth))
                                .font(.system(size: 15, weight: .bold))
                            Image(systemName: "chevron.down")
                        }
                        .foregroundColor(Color(hex: "2A0800")!)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity)
                        .background(Color.white)
                        .cornerRadius(16)
                        .shadow(color: Color.black.opacity(0.1), radius: 4, x: 0, y: 2)
                    }

                    // 日
                    Menu {
                        ForEach(days, id: \.self) { value in
                            Button(String(format: "%d日", value)) { 
                                selectedDay = value
                                updateSelectedDate()
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(String(format: "%d日", selectedDay))
                                .font(.system(size: 15, weight: .bold))
                            Image(systemName: "chevron.down")
                        }
                        .foregroundColor(Color(hex: "2A0800")!)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity)
                        .background(Color.white)
                        .cornerRadius(16)
                        .shadow(color: Color.black.opacity(0.1), radius: 4, x: 0, y: 2)
                    }

                    // リセットボタン
                    Button(action: moveToToday) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundColor(Color(hex: "2A0800")!)
                    }
                    .frame(width: 40, height: 40)
                    .background(Color.white)
                    .cornerRadius(16)
                    .shadow(color: Color.black.opacity(0.1), radius: 4, x: 0, y: 2)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 18)
                .padding(.horizontal)

                // 予定を確認ボタン
                Button(action: {
                    selectedScheduleDate = selectedDate
                    navigationPath.append(ScheduleDestination.scheduleList(selectedDate))
                }) {
                    menuButtonLabel("予定を確認")
                }
                .padding(.top, 12)
                .padding(.horizontal)

                // 他のリンク群
                VStack(spacing: 10) {
                    NavigationLink(destination: WeeklyTodoView(allSchedules: $allSchedules)) {
                        menuButtonLabel("今週のToDo")
                    }

                    NavigationLink(destination: TemplateListView(
                        allSchedules: $allSchedules,
                        templates: $templates
                    )) {
                        menuButtonLabel("ルーティン一覧")
                    }

                    NavigationLink(destination: TaskTemplateSelectionView(
                        templateManager: TaskTemplateManager.shared,
                        onSelect: { _ in },
                        showAddButton: true,
                        enableEdit: true
                    )) {
                        menuButtonLabel("タスクテンプレート一覧")
                    }
                }
                .padding(.top, 40)
                .padding(.horizontal)
                Spacer()
            }
        }
        .alert("テスト通知", isPresented: $showTestNotificationAlert) {
            Button("送信") {
                NotificationManager.shared.sendTestNotification()
            }
            Button("キャンセル", role: .cancel) {}
        } message: {
            Text("3秒後にテスト通知を送信します")
        }
        .onAppear {
            updateSelectedDate()
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
    }

    // 再利用可能なボタンラベル
    @ViewBuilder
    private func menuButtonLabel(_ title: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(Color(hex: "2A0800")!)
            Spacer()
            Image(systemName: "chevron.right")
                .foregroundColor(Color(hex: "2A0800")!)
        }
        .padding()
        .background(Color.white)
        .cornerRadius(18)
        .shadow(color: Color.black.opacity(0.08), radius: 4, x: 0, y: 2)
    }
    
    private func adjustSelectedDay() {
        let maxDay = days.max() ?? 28
        if selectedDay > maxDay {
            selectedDay = maxDay
        }
    }
    
    private func moveToToday() {
        let today = Date()
        selectedYear = Calendar.current.component(.year, from: today)
        selectedMonth = Calendar.current.component(.month, from: today)
        selectedDay = Calendar.current.component(.day, from: today)
        updateSelectedDate()
    }
}

struct ScheduleListView: View {
    let date: Date
    @Binding var templates: [TaskTemplate]
    @Binding var allSchedules: [Date: [Schedule]]
    @State private var schedules: [Schedule] = []
    @State private var isAdding = false
    @State private var editingSchedule: Schedule? = nil
    @State private var showTemplateSheet = false
    @State private var templateName = ""
    @State private var showTaskList = false
    @State private var showCopySheet = false
    @State private var selectedCopyDates: Set<Date> = []
    @StateObject private var scheduleTemplateManager = ScheduleTemplateManager.shared
    @Environment(\.presentationMode) var presentationMode
    @State private var currentTime = Date()
    let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    
    let startHour = 0
    let endHour = 23
    let hourHeight: CGFloat = 120  // 1時間の高さ（60分 × 2）
    
    
    init(date: Date, templates: Binding<[TaskTemplate]>, allSchedules: Binding<[Date: [Schedule]]>) {
        self.date = date
        self._templates = templates
        self._allSchedules = allSchedules
        self._currentDate = State(initialValue: date)
        self._tempSelectedDate = State(initialValue: date)
        
        // 初期化時に現在の日付の予定を読み込む
        let calendar = Calendar.current
        let dateKey = calendar.startOfDay(for: date)
        let initialSchedules = allSchedules.wrappedValue[dateKey] ?? []
        self._schedules = State(initialValue: initialSchedules)
        print("🏗️ ScheduleListView初期化: \(dateKey) -> \(initialSchedules.count)件")
    }
    
    // 1分あたりの高さを計算
    var heightPerMinute: CGFloat {
        return hourHeight / 60.0  // 120 / 60 = 2.0
    }
    
    // 現在時刻のY位置を計算
    private var currentTimeYPosition: CGFloat {
        let calendar = Calendar.current
        let now = currentTime
        let hour = calendar.component(.hour, from: now)
        let minute = calendar.component(.minute, from: now)
        
        // 表示範囲外の場合は-1を返す
        if hour < startHour || hour > endHour {
            return -1
        }
        
        let hourIndex = hour - startHour
        let yPosition = CGFloat(hourIndex) * hourHeight + CGFloat(minute) * heightPerMinute
        return yPosition
    }
    
    // 現在時刻の文字列を取得
    private var currentTimeString: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: currentTime)
    }
    
    @State private var showResetAlert = false
    @State private var showDatePicker = false
    @State private var currentDate: Date
    @State private var isChangingDate = false
    @State private var tempSelectedDate: Date
    @State private var dragOffset: CGFloat = 0
    @State private var isAnimating = false
    
    var body: some View {
        ZStack(alignment: .topLeading) {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
            ScrollView {
                ZStack(alignment: .topLeading) {
                    ForEach(startHour...endHour, id: \.self) { hour in
                        let hourIndex = hour - startHour
                        let y = CGFloat(hourIndex) * hourHeight
                        HStack(spacing: 0) {
                            Text(String(format: "%02d:00", hour))
                                .font(Font.custom("Futura", size: 16)) // フォントサイズを16に変更
                                .foregroundColor(Color(hex: "574D43")!)
                                .frame(width: 60, alignment: .trailing)
                                .padding(.leading, 12) // ← 左側に余白を追加
                                .padding(.trailing, 8) // ← 点線との間に余白を追加
                            // 点線
                            GeometryReader { geo in
                                Path { path in
                                    let width = geo.size.width
                                    let dash: [CGFloat] = [4, 4]
                                    path.move(to: CGPoint(x: 0, y: 0))
                                    path.addLine(to: CGPoint(x: width, y: 0))
                                }
                                .stroke(style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                                .foregroundColor(Color(hex: "574D43")!)
                            }
                            .frame(height: 1)
                        }
                        .position(x: 180, y: y)
                    }
                    
                    
                    // 現在時刻の赤い線
                    if currentTimeYPosition >= 0 {
                        // 現在時刻のラベルと赤い線を一つのHStackで表示
                        HStack(spacing: 0) {
                            // 現在時刻のラベル
                            Text(currentTimeString)
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color.red)
                                .cornerRadius(8)
                            
                            // 現在時刻の赤い線
                            Rectangle()
                                .fill(Color.red)
                                .frame(height: 2)
                            
                            Spacer()
                        }
                        .padding(.leading, 5)
                        .position(x: UIScreen.main.bounds.width / 2, y: currentTimeYPosition)
                        .id("currentTime")
                    }
                    
                    ForEach(schedules.sorted { $0.time < $1.time }) { schedule in
                        let minutesFromStart = minutesSinceStart(schedule.time)
                        let cardHeight = CGFloat(schedule.duration) * heightPerMinute

                        // 時間軸基準での正確な位置計算
                        let startHourIndex = minutesFromStart / 60  // 何時間目か
                        let startMinuteInHour = minutesFromStart % 60  // その時間内の何分目か
                        let yPosition = CGFloat(startHourIndex) * hourHeight + CGFloat(startMinuteInHour) * heightPerMinute
                        
                        // デバッグ：カードの高さと所要時間を確認
                        let _ = print("[\(schedule.title)] 所要時間: \(schedule.duration)分")
                        let _ = print("[\(schedule.title)] heightPerMinute: \(heightPerMinute)")
                        let _ = print("[\(schedule.title)] 計算されたカード高さ: \(cardHeight)")
                        let _ = print("[\(schedule.title)] Y位置: \(yPosition)")
                        let _ = print("---")
                        

                        


                        let onStatusUpdate: (TaskStatus?, String, AlternativeTask?, Date?, Date?) -> Void = { newStatus, newMemo, newAltTask, newStart, newEnd in
                            if let idx = schedules.firstIndex(where: { $0.id == schedule.id }) {
                                var updatedSchedule = schedules[idx]
                                updatedSchedule.status = newStatus
                                updatedSchedule.statusMemo = newMemo
                                updatedSchedule.pointsEarned = newStatus?.points ?? 0
                                updatedSchedule.alternativeTask = newAltTask
                                updatedSchedule.actualStartTime = newStart
                                updatedSchedule.actualEndTime = newEnd
                                if let start = newStart, let end = newEnd {
                                    let duration = Calendar.current.dateComponents([.minute], from: start, to: end).minute ?? 0
                                    updatedSchedule.actualDuration = duration
                                }
                                schedules[idx] = updatedSchedule
                            }
                        }
                        let onDelete: () -> Void = {
                            print("[ScheduleListView] onDeleteが呼び出されました: \(schedule.title)")
                            // 該当タスクの通知を削除（未配信＆配信済み）
                            NotificationManager.shared.removeTaskNotification(schedule: schedule)
                            if let idx = schedules.firstIndex(where: { $0.id == schedule.id }) {
                                schedules.remove(at: idx)
                                print("[ScheduleListView] スケジュールを削除しました")
                            } else {
                                print("[ScheduleListView] スケジュールが見つかりませんでした")
                            }
                        }
                        let onUpdate: (Schedule) -> Void = { updatedSchedule in
                            if let idx = schedules.firstIndex(where: { $0.id == schedule.id }) {
                                schedules[idx] = updatedSchedule
                            }
                        }
                        TaskCardView(
                            schedule: schedule,
                            onStatusUpdate: onStatusUpdate,
                            onDelete: onDelete,
                            onUpdate: onUpdate
                        )
                        .id(schedule.id)
                        .frame(width: UIScreen.main.bounds.width - 72, height: cardHeight)
                        .onAppear {
                            print("[TaskCardView] \(schedule.title) - フレーム高さ: \(cardHeight), 所要時間: \(schedule.duration)分")
                        }
                        .position(
                            x: UIScreen.main.bounds.width / 2 + 28,
                            y: yPosition + cardHeight / 2
                        )
                        .onTapGesture {
                            editingSchedule = schedule
                        }
                        .onAppear {
                            print("[Position] \(schedule.title) - Y位置: \(yPosition), カード中心Y: \(yPosition + cardHeight / 2)")
                            print("[Position] 15分なら終了位置: \(yPosition + 30)まで表示されるべき")
                            print("[Position] 実際のカード高さ: \(cardHeight)")
                        }
                    }
                }
                .frame(height: CGFloat(endHour - startHour + 1) * hourHeight)
                .padding(.leading, 0)
                }
                .onAppear {
                    // 現在時刻が画面中央に来るようにスクロール
                    DispatchQueue.main.async {
                        if currentTimeYPosition >= 0 {
                            proxy.scrollTo("currentTime", anchor: .center)
                        }
                    }
                }
            }
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .onReceive(timer) { _ in
            currentTime = Date()
        }

        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(dayString(currentDate))
                    .font(.headline)
                    .foregroundColor(Color(hex: "2A0800"))
                    .offset(x: dragOffset * 0.1) // スワイプ中の微細な動き
                    .opacity(isAnimating ? 0.7 : 1.0) // アニメーション中の透明度
                    .onTapGesture {
                        showDatePicker = true
                    }
            }
            ToolbarItem(placement: .navigationBarLeading) {
                HStack {
                Button(action: { presentationMode.wrappedValue.dismiss() }) {
                    Image(systemName: "chevron.left")
                        .foregroundColor(Color(hex: "2A0800"))
                    }
                    Button(action: { showTaskList = true }) {
                        HStack(spacing: 3) {
                            VStack(spacing: 2) {
                                Circle()
                                    .fill(Color(hex: "2A0800")!)
                                    .frame(width: 3, height: 3)
                                Circle()
                                    .fill(Color(hex: "2A0800")!)
                                    .frame(width: 3, height: 3)
                                Circle()
                                    .fill(Color(hex: "2A0800")!)
                                    .frame(width: 3, height: 3)
                            }
                            VStack(spacing: 2) {
                                Rectangle()
                                    .fill(Color(hex: "2A0800")!)
                                    .frame(width: 12, height: 2)
                                Rectangle()
                                    .fill(Color(hex: "2A0800")!)
                                    .frame(width: 12, height: 2)
                                Rectangle()
                                    .fill(Color(hex: "2A0800")!)
                                    .frame(width: 12, height: 2)
                            }
                        }
                    }
                    Button(action: { showResetAlert = true }) {
                        Image(systemName: "arrow.clockwise")
                            .foregroundColor(Color.red)
                    }
                }
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                HStack {
                    Button(action: { showCopySheet = true }) {
                        Image(systemName: "doc.on.doc")
                            .foregroundColor(Color(hex: "2A0800"))
                    }
                    Button(action: { showTemplateSheet = true }) {
                        Image(systemName: "square.and.arrow.down")
                            .foregroundColor(Color(hex: "2A0800"))
                    }
                    Button(action: { isAdding = true }) {
                        Image(systemName: "plus")
                            .foregroundColor(Color(hex: "2A0800"))
                    }
                }
            }
        }
        .gesture(
            DragGesture()
                .onChanged { value in
                    if !isAnimating {
                        dragOffset = value.translation.width
                    }
                }
                .onEnded { value in
                    if !isAnimating && abs(value.translation.width) > 50 {
                        let threshold: CGFloat = 50
                        if value.translation.width > threshold {
                            // 左から右へのスワイプ（前の日）
                            changeDate(by: -1)
                        } else if value.translation.width < -threshold {
                            // 右から左へのスワイプ（次の日）
                            changeDate(by: 1)
                        }
                    }
                    dragOffset = 0
                }
        )
        .onAppear {
            let appearance = UINavigationBarAppearance()
            appearance.configureWithOpaqueBackground()
            appearance.backgroundColor = UIColor.systemBackground
            appearance.titleTextAttributes = [
                .foregroundColor: UIColor(named: "2A0800") ?? UIColor(red: 42/255, green: 8/255, blue: 0/255, alpha: 1),
                .font: UIFont(name: "Cezzane", size: 20) ?? UIFont.systemFont(ofSize: 20)
            ]
            UINavigationBar.appearance().standardAppearance = appearance
            UINavigationBar.appearance().scrollEdgeAppearance = appearance
            UINavigationBar.appearance().compactAppearance = appearance
            UINavigationBar.appearance().tintColor = UIColor(named: "2A0800") ?? UIColor(red: 42/255, green: 8/255, blue: 0/255, alpha: 1)
        }
        .navigationBarBackButtonHidden(true)
        .sheet(isPresented: $isAdding) {
            ScheduleEditView(schedule: nil, date: date) { newSchedule in
                if let newSchedule = newSchedule {
                    schedules.append(newSchedule)
                    NotificationManager.shared.scheduleTaskNotification(schedule: newSchedule)
                }
                isAdding = false
            }
        }
        .sheet(item: $editingSchedule) { schedule in
            ScheduleEditView(schedule: schedule, date: date) { updated in
                if let updated = updated, let idx = schedules.firstIndex(of: schedule) {
                    schedules[idx] = updated
                    // 古い通知を削除してから新しい通知を設定
                    NotificationManager.shared.removeTaskNotification(schedule: schedule)
                    NotificationManager.shared.scheduleTaskNotification(schedule: updated)
                } else if updated == nil {
                    // 削除の場合（nilが返された場合）
                    if let idx = schedules.firstIndex(of: schedule) {
                        schedules.remove(at: idx)
                    }
                }
                editingSchedule = nil
            }
        }
        .sheet(isPresented: $showTaskList) {
            TaskListView(date: date, schedules: schedules, onSave: { updatedSchedules in
                schedules = updatedSchedules
            })
        }
        .sheet(isPresented: $showCopySheet) {
            ScheduleCopySheet(
                schedules: schedules,
                selectedDates: $selectedCopyDates,
                onApply: { dates in
                    copySchedulesToDates(dates)
                    showCopySheet = false
                    selectedCopyDates.removeAll()
                },
                onCancel: {
                    showCopySheet = false
                    selectedCopyDates.removeAll()
                }
            )
        }
        .sheet(isPresented: $showTemplateSheet) {
            VStack(spacing: 24) {
                Text("ルーティン名を入力")
                    .font(.headline)
                TextField("ルーティン名", text: $templateName)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                    .padding()
                Button(action: {
                    guard !templateName.isEmpty else { return }
                    // 現在のschedulesからTaskTemplate配列を生成
                    let taskTemplates: [TaskTemplate] = schedules.map { schedule in
                        TaskTemplate(
                            title: schedule.title,
                            duration: schedule.duration,
                            memo: schedule.memo,
                            color: schedule.color,
                            startTime: schedule.time
                        )
                    }
                    let newRoutine = RoutineTemplate(title: templateName, tasks: taskTemplates)
                    RoutineTemplateManager.shared.addRoutine(newRoutine)
                    templateName = ""
                    showTemplateSheet = false
                }) {
                    Text("ルーティンとして保存")
                        .font(.title2)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.accentColor)
                        .foregroundColor(.white)
                        .cornerRadius(10)
                }
                Button("キャンセル", role: .cancel) {
                    showTemplateSheet = false
                    templateName = ""
                }
            }
            .padding()
            .presentationDetents([.medium, .large])
        }
        .alert(isPresented: $showResetAlert) {
            Alert(
                title: Text("予定をリセットしますか？"),
                message: Text("この操作は取り消せません。"),
                primaryButton: .destructive(Text("リセット")) {
                    resetSchedules()
                },
                secondaryButton: .cancel()
            )
        }
        .sheet(isPresented: $showDatePicker) {
            NavigationView {
                VStack {
                    DatePicker("日付を選択", selection: $tempSelectedDate, displayedComponents: .date)
                        .datePickerStyle(.graphical)
                        .padding()
                    
                    HStack {
                        Button("キャンセル") {
                            showDatePicker = false
                        }
                        .foregroundColor(.gray)
                        
                        Spacer()
                        
                        Button("決定") {
                            // 日付変更を実行
                            updateSchedulesForNewDate(tempSelectedDate)
                            showDatePicker = false
                        }
                        .foregroundColor(Color(hex: "2A0800"))
                    }
                    .padding()
                }
                .navigationTitle("日付を選択")
                .navigationBarTitleDisplayMode(.inline)
            }
        }
        .onAppear {
            // 画面表示時に現在の日付の予定をallSchedulesに保存
            saveCurrentSchedulesToAllSchedules()
        }
        .onChange(of: schedules) { newSchedules in
            print("🔄 schedules変更検知: \(newSchedules.count)件, isChangingDate: \(isChangingDate)")
            // 日付変更中でない場合のみ自動保存
            if !isChangingDate {
                print("💾 自動保存実行")
                saveCurrentSchedulesToAllSchedules()
            } else {
                print("⏸️ 日付変更中のため自動保存をスキップ")
            }
        }
        .onChange(of: currentDate) { newDate in
            print("🔄 currentDate変更検知: \(newDate)")
            // 日付変更は手動で制御するため、ここでは何もしない
        }
        
        }
    }
    
    func minutesSinceStart(_ date: Date) -> Int {
        var calendar = Calendar.current
        calendar.timeZone = TimeZone.current  // 明示的にタイムゾーンを設定
        
        let comp = calendar.dateComponents([.hour, .minute], from: date)
        let hour = comp.hour ?? 0
        let minute = comp.minute ?? 0
        let result = (hour - startHour) * 60 + minute
        

        
        return result
    }
    
    func dayString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ja_JP")
        formatter.dateFormat = "M月d日の予定"
        return formatter.string(from: date)
    }
    
    private func changeDate(by days: Int) {
        guard !isAnimating else { return }
        
        isAnimating = true
        
        withAnimation(.easeInOut(duration: 0.3)) {
            let calendar = Calendar.current
            let newDate = calendar.date(byAdding: .day, value: days, to: currentDate) ?? currentDate
            updateSchedulesForNewDate(newDate)
        }
        
        // アニメーション完了後にフラグをリセット
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            isAnimating = false
        }
    }
    
    var totalMinutes: Int {
        (endHour - startHour) * 60
    }
    
    private func copySchedulesToDates(_ dates: Set<Date>) {
        let calendar = Calendar.current
        for schedule in schedules {
            for date in dates {
                let dateComponents = calendar.dateComponents([.year, .month, .day], from: date)
                var finalComponents = dateComponents
                let scheduleTime = calendar.dateComponents([.hour, .minute], from: schedule.time)
                finalComponents.hour = scheduleTime.hour
                finalComponents.minute = scheduleTime.minute
                if let newTime = calendar.date(from: finalComponents) {
                    let newSchedule = Schedule(
                        title: schedule.title,
                        time: newTime,
                        duration: schedule.duration,
                        memo: schedule.memo,
                        color: schedule.color
                    )
                    let dateKey = calendar.startOfDay(for: newTime)
                    if allSchedules[dateKey] != nil {
                        allSchedules[dateKey]!.append(newSchedule)
                    } else {
                        allSchedules[dateKey] = [newSchedule]
                    }
                    NotificationManager.shared.scheduleTaskNotification(schedule: newSchedule)
                }
            }
        }
    }
    
    private func resetSchedules() {
        // 現在のスケジュールの通知をすべて削除
        for schedule in schedules {
            NotificationManager.shared.removeTaskNotification(schedule: schedule)
        }
        schedules.removeAll()
        let calendar = Calendar.current
        let dateKey = calendar.startOfDay(for: currentDate)
        allSchedules[dateKey] = []
    }
    
    private func saveCurrentSchedulesToAllSchedules() {
        // 日付変更中は保存しない
        guard !isChangingDate else { 
            print("⏸️ 日付変更中のため自動保存をスキップ")
            return 
        }
        
        let calendar = Calendar.current
        let dateKey = calendar.startOfDay(for: currentDate)
        let today = calendar.startOfDay(for: Date())
        let isToday = calendar.isDate(currentDate, inSameDayAs: Date())
        
        print("💾 自動保存: \(dateKey) -> \(schedules.count)件 (今日: \(isToday))")
        print("  - currentDate: \(currentDate)")
        print("  - dateKey: \(dateKey)")
        print("  - today: \(today)")
        
        allSchedules[dateKey] = schedules
    }
    
    private func updateSchedulesForNewDate(_ newDate: Date) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let currentDateKey = calendar.startOfDay(for: currentDate)
        let newDateKey = calendar.startOfDay(for: newDate)
        
        let isCurrentToday = calendar.isDate(currentDate, inSameDayAs: Date())
        let isNewToday = calendar.isDate(newDate, inSameDayAs: Date())
        
        print("🔄 日付変更開始: \(currentDate) -> \(newDate)")
        print("📅 変更前の予定数: \(schedules.count)")
        print("📆 日付情報:")
        print("  - 今日: \(today)")
        print("  - 現在の日付が今日: \(isCurrentToday)")
        print("  - 新しい日付が今日: \(isNewToday)")
        print("  - 現在の日付キー: \(currentDateKey)")
        print("  - 新しい日付キー: \(newDateKey)")
        
        // デバッグ: 保存前のallSchedulesの状態を確認
        print("🔍 保存前のallSchedules状態:")
        print("  - 現在の日付キー(\(currentDateKey)): \(allSchedules[currentDateKey]?.count ?? 0)件")
        print("  - 新しい日付キー(\(newDateKey)): \(allSchedules[newDateKey]?.count ?? 0)件")
        print("  - 今日キー(\(today)): \(allSchedules[today]?.count ?? 0)件")
        
        // 現在の予定をallSchedulesに保存
        allSchedules[currentDateKey] = schedules
        print("💾 現在の予定を保存: \(currentDateKey) -> \(schedules.count)件")
        
        // デバッグ: 保存後のallSchedulesの状態を確認
        print("🔍 保存後のallSchedules状態:")
        print("  - 現在の日付キー(\(currentDateKey)): \(allSchedules[currentDateKey]?.count ?? 0)件")
        print("  - 新しい日付キー(\(newDateKey)): \(allSchedules[newDateKey]?.count ?? 0)件")
        print("  - 今日キー(\(today)): \(allSchedules[today]?.count ?? 0)件")
        
        // 新しい日付の予定を取得
        let newSchedules = allSchedules[newDateKey] ?? []
        print("📥 新しい日付の予定を取得: \(newDateKey) -> \(newSchedules.count)件")
        
        // 日付変更フラグを設定
        isChangingDate = true
        
        // 日付と予定を同時に更新
        currentDate = newDate
        schedules = newSchedules
        
        print("✅ 予定を更新完了: \(newSchedules.count)件")
        
        // 少し遅延してフラグをリセット
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            self.isChangingDate = false
            print("🏁 日付変更完了")
        }
    }
}

struct TaskCardView: View {
    let schedule: Schedule
    var onDelete: (() -> Void)? = nil
    @State private var showStatusSheet = false
    @State private var selectedStatus: TaskStatus?
    @State private var statusMemo: String
    @State private var showAlternativeTaskSheet = false
    @State private var alternativeTask: AlternativeTask?
    @State private var showDeleteAlert = false
    @State private var showSaveSuccessAlert = false
    @State private var actualStartTime: Date?
    @State private var actualEndTime: Date?
    @StateObject private var taskTemplateManager = TaskTemplateManager.shared
    var onStatusUpdate: ((TaskStatus?, String, AlternativeTask?, Date?, Date?) -> Void)?
    // 編集用
    @State private var showEditSheet = false
    @State private var editedSchedule: Schedule? = nil
    var onUpdate: ((Schedule) -> Void)? = nil
    // 編集用State変数
    @State private var editTime: Date
    @State private var editDuration: Int
    @State private var editColor: Color
    // グラデーション色用のState変数
    @State private var gradientColor1: Color = .red
    @State private var gradientColor2: Color = .blue
    // ↓ここから追加
    enum DurationInputMode: String, CaseIterable, Identifiable {
        case duration = "所要時間を設定"
        case endTime = "終了時間を設定"
        var id: String { self.rawValue }
    }
    @State private var durationInputMode: DurationInputMode = .duration
    @State private var endTime: Date
    // 色選択用の独立した変数
    @State private var colorInputMode: DurationInputMode = .duration
    
    // 長押し+スワイプで時間調整用の変数
    @State private var isLongPressing = false
    @State private var dragOffset: CGFloat = 0
    @State private var initialTime: Date = Date()
    @State private var previewTime: Date = Date() // プレビュー用の時間
    @State private var showTimePreview = false // 時間プレビュー表示フラグ
    
    init(schedule: Schedule, onStatusUpdate: ((TaskStatus?, String, AlternativeTask?, Date?, Date?) -> Void)? = nil, onDelete: (() -> Void)? = nil, onUpdate: ((Schedule) -> Void)? = nil) {
        self.schedule = schedule
        self.onStatusUpdate = onStatusUpdate
        self.onDelete = onDelete
        self.onUpdate = onUpdate
        _selectedStatus = State(initialValue: schedule.status)
        _statusMemo = State(initialValue: schedule.statusMemo)
        _alternativeTask = State(initialValue: schedule.alternativeTask)
        _actualStartTime = State(initialValue: schedule.actualStartTime)
        _actualEndTime = State(initialValue: schedule.actualEndTime)
        // 追加: 編集用State初期化
        _editTime = State(initialValue: schedule.time)
        _editDuration = State(initialValue: schedule.duration)
        
        // 色の初期化処理
        let existingColor = schedule.color
        if existingColor.contains("-") {
            // グラデーション色の場合
            let hexes = existingColor.split(separator: "-").map { String($0) }
            if hexes.count == 2 {
                _colorInputMode = State(initialValue: .endTime)
                _gradientColor1 = State(initialValue: Color(hex: hexes[0]) ?? .red)
                _gradientColor2 = State(initialValue: Color(hex: hexes[1]) ?? .blue)
                _editColor = State(initialValue: Color(hex: hexes[0]) ?? .blue) // 開始色を設定
            } else {
                _colorInputMode = State(initialValue: .duration)
                _editColor = State(initialValue: Color(hex: existingColor) ?? .blue)
            }
        } else {
            // 単色の場合
            _colorInputMode = State(initialValue: .duration)
            _editColor = State(initialValue: Color(hex: existingColor) ?? .blue)
        }
        
        // ↓ここでendTime初期化
        let calendar = Calendar.current
        let startHour = calendar.component(.hour, from: schedule.time)
        let startMinute = calendar.component(.minute, from: schedule.time)
        let totalMinutes = startMinute + schedule.duration
        let endHour = startHour + (totalMinutes / 60)
        let endMinute = totalMinutes % 60
        let calculatedEndTime = calendar.date(bySettingHour: endHour, minute: endMinute, second: 0, of: schedule.time) ?? Date()
        _endTime = State(initialValue: calculatedEndTime)
    }
    
    private var cardContent: some View {
        let fontSize: CGFloat = schedule.duration < 30 ? 18 : 22
        let durationFontSize: CGFloat = schedule.duration < 30 ? 14 : 16
        let verticalPadding: CGFloat = schedule.duration < 30 ? 2 : 8
        let isTemplateTask: Bool = taskTemplateManager.templates.contains { template in
            schedule.title.contains(template.title)
        }
        
        return ZStack {
            // タップ可能な背景
            Color.clear
                .contentShape(Rectangle())
            
            // コンテンツ
            HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(schedule.title)
                    .font(.system(size: fontSize, weight: .semibold, design: .default))
                            .foregroundColor(.primary)
                            .lineLimit(1)
                        HStack {
                    if schedule.status != nil {
                        Text(schedule.status?.rawValue ?? "")
                                .font(.caption)
                            .foregroundColor(schedule.status?.color)
                            if schedule.pointsEarned > 0 && isTemplateTask {
                                Text("+\(String(format: "%.2f", schedule.pointsEarned))pt")
                                    .font(.caption)
                                    .foregroundColor(.blue)
                        }
                    } else {
                        // 未選択の場合は透明なスペーサーを配置して高さを維持
                        Text("")
                            .font(.caption)
                            .foregroundColor(.clear)
                            }
                        }
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 4) {
                Text("\(schedule.duration)分")
                    .font(.system(size: durationFontSize, weight: .medium))
                            .foregroundColor(.gray)
                        HStack(spacing: 2) {
                            if schedule.alternativeTask != nil {
                                Image(systemName: "arrow.triangle.2.circlepath")
                                    .foregroundColor(.purple)
                                    .font(.caption2)
                            }
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundColor(.gray)
                        }
                    }
                    
                    // 時間調整ボタン
                    VStack(spacing: 6) {
                        Button(action: {
                            // 時間を10分早く
                            let newTime = Calendar.current.date(byAdding: .minute, value: -10, to: schedule.time) ?? schedule.time
                            var updatedSchedule = schedule
                            updatedSchedule.time = newTime
                            onUpdate?(updatedSchedule)
                        }) {
                            Image(systemName: "chevron.up")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(Color(hex: "2A0800"))
                                .frame(width: 32, height: 32)
                                .background(Color(hex: "2A0800").opacity(0.15))
                                .cornerRadius(8)
                        }
                        
                        Button(action: {
                            // 時間を10分遅く
                            let newTime = Calendar.current.date(byAdding: .minute, value: 10, to: schedule.time) ?? schedule.time
                            var updatedSchedule = schedule
                            updatedSchedule.time = newTime
                            onUpdate?(updatedSchedule)
                        }) {
                            Image(systemName: "chevron.down")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(Color(hex: "2A0800"))
                                .frame(width: 32, height: 32)
                                .background(Color(hex: "2A0800").opacity(0.15))
                                .cornerRadius(8)
                        }
                    }
                }
                .padding(.horizontal, 12)
                 .padding(.vertical, verticalPadding)
        }
    }
    
    // 時間文字列を生成する関数
    private func timeString(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }
    
    // 時間プレビュー用のビュー
    private var timePreviewView: some View {
        VStack(spacing: 4) {
            Text("指を離すと")
                .font(.caption2)
                .foregroundColor(.gray)
            
            Text(timeString(from: previewTime))
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(.blue)
            
            Text("に設定されます")
                .font(.caption2)
                .foregroundColor(.gray)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.white)
                .shadow(radius: 2)
        )
        .opacity(showTimePreview ? 1.0 : 0.0)
        .animation(.easeInOut(duration: 0.2), value: showTimePreview)
    }
    
    private var cardBackground: some View {
            Group {
                let colorString = schedule.color
                let isGradient = colorString.contains("-")
                if isGradient {
                    let hexes = colorString.split(separator: "-").map { String($0) }
                    let colors = hexes.compactMap { Color(hex: $0) }
                    if colors.count == 2 {
                        LinearGradient(
                            gradient: Gradient(colors: colors),
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    .opacity(0.6)
                    } else {
                    Color.blue.opacity(0.6)
                    }
                } else if !colorString.isEmpty, let c = Color(hex: colorString) {
                c.opacity(0.6)
                } else {
                Color.blue.opacity(0.6)
                }
            }
    }
    
    private var mainButton: some View {
            cardContent
        .onAppear {
            // scheduleの状態が変更されたときにselectedStatusを更新
            selectedStatus = schedule.status
            
            // 時間の同期
            editTime = schedule.time
            editDuration = schedule.duration
            
            let colorString = schedule.color
            let isGradient = colorString.contains("-")
            if isGradient {
                let hexes = colorString.split(separator: "-").map { String($0) }
                print("[TaskCardView] グラデーション色: \(hexes)")
            } else if let _ = Color(hex: colorString) {
                print("[TaskCardView] 単色: \(colorString)")
            } else {
                print("[TaskCardView] 色変換失敗: \(colorString)")
            }
        }
        .onChange(of: schedule.status) { newStatus in
            selectedStatus = newStatus
        }
        .onChange(of: schedule.time) { newTime in
            editTime = newTime
        }
        .onChange(of: schedule.duration) { newDuration in
            editDuration = newDuration
        }
            .onTapGesture {
                // タップで編集画面を開く
                print("[TaskCardView] タップ検知")
                showStatusSheet = true
        }
    }
    
    var body: some View {
        mainButton
            .frame(maxWidth: .infinity, maxHeight: CGFloat(schedule.duration) * 2.0)
            .background(cardBackground)
            .cornerRadius(10)
            .shadow(radius: 2)
            .opacity(isLongPressing ? 0.7 : 1.0)
            .offset(y: isLongPressing ? dragOffset : 0)
            .animation(.easeInOut(duration: 0.1), value: isLongPressing)
            .animation(.easeInOut(duration: 0.1), value: dragOffset)
        .sheet(isPresented: $showStatusSheet) {
                TaskEditSheetView(
                    schedule: schedule,
                    selectedStatus: $selectedStatus,
                    statusMemo: $statusMemo,
                    alternativeTask: $alternativeTask,
                    actualStartTime: $actualStartTime,
                    actualEndTime: $actualEndTime,
                    editTime: $editTime,
                    editDuration: $editDuration,
                    editColor: $editColor,
                    gradientColor1: $gradientColor1,
                    gradientColor2: $gradientColor2,
                    colorInputMode: $colorInputMode,
                    durationInputMode: $durationInputMode,
                    endTime: $endTime,
                    showSaveSuccessAlert: $showSaveSuccessAlert,
                    onSave: { updated in
                        onUpdate?(updated)
                        onStatusUpdate?(selectedStatus, statusMemo, alternativeTask, actualStartTime, actualEndTime)
                        showStatusSheet = false
                    },
                    onUpdate: { updated in
                        print("[DEBUG] onUpdate呼び出し - updated.isUsingAlternativeTask: \(updated.isUsingAlternativeTask)")
                        print("[DEBUG] onUpdate呼び出し - updated.title: \(updated.title)")
                        onUpdate?(updated)
                    },
                    onCancel: {
                        showStatusSheet = false
                    },
                    onDelete: {
                        print("[TaskCardView] 削除ボタンが押されました")
                        onDelete?()
                        showStatusSheet = false
                    }
                )
            }
            .alert(isPresented: $showDeleteAlert) {
                Alert(
                    title: Text("この予定を削除しますか？"),
                    message: Text("この操作は取り消せません。"),
                    primaryButton: .destructive(Text("削除")) {
                        print("[TaskCardView] 削除ボタンが押されました")
                        onDelete?()
                        showStatusSheet = false
                    },
                    secondaryButton: .cancel()
                )
            }
            .alert("タスクテンプレート", isPresented: $showSaveSuccessAlert) {
                Button("OK") {
                    showSaveSuccessAlert = false
                }
            } message: {
                Text("「\(schedule.title)」をテンプレートとして保存しました")
            }
            .sheet(item: $editedSchedule) { editing in
                ScheduleEditView(schedule: editing, date: editing.time) { updated in
                    if let updated = updated {
                        // 古い通知を削除してから新しい通知を設定
                        NotificationManager.shared.removeTaskNotification(schedule: editing)
                        NotificationManager.shared.scheduleTaskNotification(schedule: updated)
                        onUpdate?(updated)
                    }
                    showEditSheet = false
                }
            }
    }
    }

struct TaskEditSheetView: View {
    let schedule: Schedule
    @Binding var selectedStatus: TaskStatus?
    @Binding var statusMemo: String
    @Binding var alternativeTask: AlternativeTask?
    @Binding var actualStartTime: Date?
    @Binding var actualEndTime: Date?
    @Binding var editTime: Date
    @Binding var editDuration: Int
    @Binding var editColor: Color
    @Binding var gradientColor1: Color
    @Binding var gradientColor2: Color
    @Binding var colorInputMode: TaskCardView.DurationInputMode
    @Binding var durationInputMode: TaskCardView.DurationInputMode
    @Binding var endTime: Date
    @Binding var showSaveSuccessAlert: Bool
    @StateObject private var taskTemplateManager = TaskTemplateManager.shared
    @StateObject private var weeklyTodoManager = WeeklyTodoManager.shared
    @State private var showDuplicateTemplateAlert = false
    @State private var pendingTemplate: TaskTemplate?
    @State private var editTitle: String = ""
    @State private var altDurationInputMode: TaskCardView.DurationInputMode = .duration
    @State private var altEndTime: Date = Date()
    @State private var showWeeklyTodoSheet = false
    @State private var showTaskTemplateSheet = false
    
    // 時間と分を別々に管理する変数
    @State private var durationHours: Int = 0
    @State private var durationMinutes: Int = 30
    
    // 代替タスク用の時間と分を別々に管理する変数
    @State private var altDurationHours: Int = 0
    @State private var altDurationMinutes: Int = 30
    
    // 現在のスケジュール状態を追跡する変数
    @State private var currentSchedule: Schedule
    
    // 元の値を保存するための変数
    @State private var originalDuration: Int
    @State private var originalEndTime: Date
    
    private var editEndTimeString: String {
        let endTime = Calendar.current.date(byAdding: .minute, value: editDuration, to: editTime) ?? editTime
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: endTime)
    }
    
    // 実行状態ビュー
    private var executionStatusView: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("実行状態")
                    .font(.custom("Poppins-Medium", size: 16))
                    .foregroundColor(Color(hex: "2A0800"))
                
                Spacer()
                
                // 獲得ポイント表示
                if let status = selectedStatus {
                    Text(status == .delayed ? "0.5pt" : "\(Int(status.points))pt")
                        .font(.custom("Poppins-Medium", size: 14))
                        .foregroundColor(Color(hex: "2A0800"))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color(hex: "2A0800").opacity(0.1))
                        .cornerRadius(8)
                }
            }
            
            Picker("状態", selection: Binding(
                get: { selectedStatus },
                set: { selectedStatus = $0 }
            )) {
                Text("未選択").tag(TaskStatus?.none)
                ForEach(TaskStatus.allCases.filter { $0 != .notStarted }) { status in
                    Text(status.rawValue).tag(Optional(status))
                }
            }
            .pickerStyle(.segmented)
        }
        .frame(maxHeight: 50)
        .padding()
        .background(Color.white)
        .cornerRadius(20)
        .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 4)
        .padding(.horizontal, 24)
    }
    
    let onSave: (Schedule) -> Void
    let onUpdate: (Schedule) -> Void
    let onCancel: () -> Void
    let onDelete: () -> Void
    
    init(schedule: Schedule, selectedStatus: Binding<TaskStatus?>, statusMemo: Binding<String>, alternativeTask: Binding<AlternativeTask?>, actualStartTime: Binding<Date?>, actualEndTime: Binding<Date?>, editTime: Binding<Date>, editDuration: Binding<Int>, editColor: Binding<Color>, gradientColor1: Binding<Color>, gradientColor2: Binding<Color>, colorInputMode: Binding<TaskCardView.DurationInputMode>, durationInputMode: Binding<TaskCardView.DurationInputMode>, endTime: Binding<Date>, showSaveSuccessAlert: Binding<Bool>, onSave: @escaping (Schedule) -> Void, onUpdate: @escaping (Schedule) -> Void, onCancel: @escaping () -> Void, onDelete: @escaping () -> Void) {
        self.schedule = schedule
        self._selectedStatus = selectedStatus
        self._statusMemo = statusMemo
        self._alternativeTask = alternativeTask
        self._actualStartTime = actualStartTime
        self._actualEndTime = actualEndTime
        self._editTime = editTime
        self._editDuration = editDuration
        self._editColor = editColor
        self._gradientColor1 = gradientColor1
        self._gradientColor2 = gradientColor2
        self._colorInputMode = colorInputMode
        self._durationInputMode = durationInputMode
        self._endTime = endTime
        self._showSaveSuccessAlert = showSaveSuccessAlert
        self.onSave = onSave
        self.onUpdate = onUpdate
        self.onCancel = onCancel
        self.onDelete = onDelete
        
        // 現在のスケジュール状態を初期化
        self._currentSchedule = State(initialValue: schedule)
        
        // 元の値を保存
        self._originalDuration = State(initialValue: schedule.duration)
        self._originalEndTime = State(initialValue: Calendar.current.date(byAdding: .minute, value: schedule.duration, to: schedule.time) ?? schedule.time)
        
        // 時間と分を初期化
        self._durationHours = State(initialValue: schedule.duration / 60)
        self._durationMinutes = State(initialValue: schedule.duration % 60)
        
        // 代替タスク用の時間と分を初期化
        let altDuration = alternativeTask.wrappedValue?.duration ?? 30
        self._altDurationHours = State(initialValue: altDuration / 60)
        self._altDurationMinutes = State(initialValue: altDuration % 60)
    }
    
    var body: some View {
        ZStack(alignment: .bottom) {
            Color(hex: "D4E1E8")!.ignoresSafeArea()
            
            // メインコンテンツ
            ScrollView {
                VStack(spacing: 24) {
                    // タイトル
                    Text("タスクを編集")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundColor(Color(hex: "2A0800"))
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 32)
                        .padding(.bottom, 8)
                
                    // 実行状態
                    executionStatusView
                
                    // タスク名
                    VStack(alignment: .leading, spacing: 16) {
                        Text("タスク名")
                            .font(.custom("Poppins-Medium", size: 16))
                            .foregroundColor(Color(hex: "2A0800"))
                        TextField("タスク名を入力", text: $editTitle)
                            .font(.custom("Poppins-Regular", size: 18))
                            .foregroundColor(Color(hex: "2A0800"))
                            .padding(10)
                            .background(Color(.systemGray6))
                            .cornerRadius(10)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .stroke(Color.gray.opacity(0.15), lineWidth: 1)
                            )
                    }
                    .padding()
                    .background(Color.white)
                    .cornerRadius(20)
                    .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 4)
                    .padding(.horizontal, 24)
                
                    // 開始時間・所要時間・色
                    VStack(alignment: .leading, spacing: 8) {
                        DatePicker("開始時間", selection: $editTime, displayedComponents: .hourAndMinute)
                            .accentColor(Color(hex: "2A0800"))
                        
                        Picker("入力方法", selection: $durationInputMode) {
                            ForEach(TaskCardView.DurationInputMode.allCases) { mode in
                                Text(mode.rawValue).tag(mode)
                            }
                        }
                        .pickerStyle(SegmentedPickerStyle())
                        
                        if durationInputMode == .duration {
                        HStack {
                            Text("所要時間:")
                                .font(.custom("Poppins-Medium", size: 16))
                                .foregroundColor(Color(hex: "2A0800"))
                            Spacer()
                        }
                        
                        HStack(spacing: 24) {
                            DurationPicker(
                                selection: Binding(
                                    get: { durationHours * 60 + durationMinutes },
                                    set: { 
                                        durationHours = $0 / 60
                                        durationMinutes = $0 % 60
                                    }
                                ),
                                label: "所要時間"
                            )
                        }
                        .onChange(of: durationHours) { _ in
                            editDuration = durationHours * 60 + durationMinutes
                        }
                        .onChange(of: durationMinutes) { _ in
                            editDuration = durationHours * 60 + durationMinutes
                            }
                            
                        HStack {
                            Text("終了時間:")
                                .font(.custom("Poppins-Medium", size: 16))
                                .foregroundColor(Color(hex: "2A0800"))
                            Spacer()
                            Text(editEndTimeString)
                                .font(.custom("Poppins-Medium", size: 16))
                                .foregroundColor(Color(hex: "2A0800"))
                            }
                        } else {
                            HStack {
                                Text("終了時間:")
                                    .font(.custom("Poppins-Medium", size: 16))
                                    .foregroundColor(Color(hex: "2A0800"))
                                DatePicker("", selection: $endTime, displayedComponents: .hourAndMinute)
                                    .labelsHidden()
                                    .accentColor(Color(hex: "2A0800"))
                            }
                            .onChange(of: endTime) { newEnd in
                                let cal = Calendar.current
                                let diff = cal.dateComponents([.minute], from: editTime, to: newEnd).minute ?? 0
                                editDuration = max(0, diff)
                            }
                        }
                    }
                    .padding()
                    .background(Color.white)
                    .cornerRadius(20)
                    .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 4)
                    .padding(.horizontal, 24)
                
                    // 代替タスク
                    VStack(alignment: .leading, spacing: 16) {
                        Text("代替タスク")
                            .font(.custom("Poppins-Medium", size: 16))
                            .foregroundColor(Color(hex: "2A0800"))
                        
                        // 今週のToDoから選択ボタン
                        Button(action: { showWeeklyTodoSheet = true }) {
                            HStack {
                                Image(systemName: "star.fill")
                            .foregroundColor(Color(hex: "2A0800"))
                                Text("今週のToDoから選択")
                            .font(.custom("Poppins-Medium", size: 16))
                            .foregroundColor(Color(hex: "2A0800"))
                            }
                            .padding(10)
                            .background(Color(.systemGray6))
                            .cornerRadius(10)
                        }
                        
                        // タスクテンプレートから選択ボタン
                        Button(action: { showTaskTemplateSheet = true }) {
                    HStack {
                                Image(systemName: "list.bullet.clipboard")
                                    .foregroundColor(Color(hex: "2A0800"))
                                Text("タスクテンプレートから選択")
                                .font(.custom("Poppins-Medium", size: 16))
                                .foregroundColor(Color(hex: "2A0800"))
                            }
                            .padding(10)
                            .background(Color(.systemGray6))
                            .cornerRadius(10)
                        }
                        
                        // 直接編集UI
                        TextField("タイトル", text: Binding(
                            get: { alternativeTask?.title ?? "" },
                            set: { newValue in
                                if alternativeTask == nil {
                                    alternativeTask = AlternativeTask(title: newValue)
                                } else {
                                    alternativeTask?.title = newValue
                                }
                            }
                        ))
                        .font(.custom("Poppins-Regular", size: 18))
                        .foregroundColor(Color(hex: "2A0800"))
                        .padding(10)
                        .background(Color(.systemGray6))
                        .cornerRadius(10)
                        Picker("代替タスク入力方法", selection: $altDurationInputMode) {
                            ForEach(TaskCardView.DurationInputMode.allCases) { mode in
                                Text(mode.rawValue).tag(mode)
                            }
                        }
                        .pickerStyle(SegmentedPickerStyle())
                        .accentColor(Color(hex: "2A0800"))
                        
                        HStack {
                            Text("所要時間:")
                                .font(.custom("Poppins-Medium", size: 16))
                                .foregroundColor(Color(hex: "2A0800"))
                            Spacer()
                            if altDurationInputMode == .endTime {
                                let duration = alternativeTask?.duration ?? 30
                                let hours = duration / 60
                                let minutes = duration % 60
                                Text(hours > 0 ? "\(hours)時間\(minutes)分" : "\(minutes)分")
                                    .font(.custom("Poppins-Medium", size: 16))
                                    .foregroundColor(Color(hex: "2A0800"))
                            }
                        }
                        
                        if altDurationInputMode == .duration {
                            HStack(spacing: 24) {
                                DurationPicker(
                                    selection: Binding(
                                        get: { altDurationHours * 60 + altDurationMinutes },
                                        set: { 
                                            altDurationHours = $0 / 60
                                            altDurationMinutes = $0 % 60
                                        }
                                    ),
                                    label: "所要時間"
                                )
                            }
                            .onChange(of: altDurationHours) { _ in
                                let newDuration = altDurationHours * 60 + altDurationMinutes
                                    if alternativeTask == nil {
                                                alternativeTask = AlternativeTask(title: "", duration: newDuration)
                                    } else {
                                                alternativeTask?.duration = newDuration
                                            }
                                        }
                            .onChange(of: altDurationMinutes) { _ in
                                let newDuration = altDurationHours * 60 + altDurationMinutes
                                            if alternativeTask == nil {
                                                alternativeTask = AlternativeTask(title: "", duration: newDuration)
                                            } else {
                                                alternativeTask?.duration = newDuration
                                }
                            }
                        } else {
                            HStack {
                                Text("終了時間:")
                                    .font(.custom("Poppins-Medium", size: 16))
                                    .foregroundColor(Color(hex: "2A0800"))
                                DatePicker("", selection: $altEndTime, displayedComponents: .hourAndMinute)
                            .labelsHidden()
                            .accentColor(Color(hex: "2A0800"))
                            }
                            .onChange(of: altEndTime) { newEnd in
                                // タスクの開始時刻を基準として代替タスクの所要時間を計算
                                let cal = Calendar.current
                                let diff = cal.dateComponents([.minute], from: editTime, to: newEnd).minute ?? 0
                                let newDuration = max(5, diff)
                                
                                if alternativeTask == nil {
                                    alternativeTask = AlternativeTask(title: "", duration: newDuration)
                                } else {
                                    alternativeTask?.duration = newDuration
                                }
                            }
                        }
                        TextField("メモ", text: Binding(
                            get: { alternativeTask?.memo ?? "" },
                            set: { newValue in
                                if alternativeTask == nil {
                                    alternativeTask = AlternativeTask(title: "", memo: newValue)
                                } else {
                                    alternativeTask?.memo = newValue
                                }
                            }
                        ))
                        .font(.custom("Poppins-Regular", size: 16))
                        .foregroundColor(Color(hex: "2A0800"))
                        .padding(10)
                        .background(Color(.systemGray6))
                        .cornerRadius(10)
                        
                        // 代替タスクを使用/本来のタスクに戻すボタン
                        Button(action: {
                            // 現在のUI状態に基づいて処理を分岐
                            let isCurrentlyShowingAlternativeTask = alternativeTask?.title == editTitle
                            print("[DEBUG] ボタンタップ - isCurrentlyShowingAlternativeTask: \(isCurrentlyShowingAlternativeTask)")
                            print("[DEBUG] ボタンタップ - alternativeTask?.title: \(alternativeTask?.title ?? "nil")")
                            print("[DEBUG] ボタンタップ - editTitle: \(editTitle)")
                            
                            if isCurrentlyShowingAlternativeTask {
                                // 本来のタスクに戻す
                                print("[DEBUG] 本来のタスクに戻す処理開始")
                                if let originalTitle = currentSchedule.originalTitle,
                                   let originalDuration = currentSchedule.originalDuration {
                                    print("[DEBUG] 元のタイトル: \(originalTitle), 元の所要時間: \(originalDuration)")
                                    editTitle = originalTitle
                                    editDuration = originalDuration
                                    
                                    // 元のタスクの色情報を復元
                                    if let originalColor = currentSchedule.originalColor {
                                        print("[DEBUG] 元の色: \(originalColor)")
                                        if originalColor.contains("-") {
                                            // グラデーション色の場合
                                            let hexes = originalColor.split(separator: "-").map { String($0) }
                                            if hexes.count == 2 {
                                                gradientColor1 = Color(hex: hexes[0]) ?? .red
                                                gradientColor2 = Color(hex: hexes[1]) ?? .blue
                                                colorInputMode = .endTime
                                            }
                                        } else {
                                            // 単色の場合
                                            editColor = Color(hex: originalColor) ?? .blue
                                            colorInputMode = .duration
                                        }
                                    }
                                    
                                    // 元のタスクの終了時間に更新
                                    altEndTime = Calendar.current.date(byAdding: .minute, value: originalDuration, to: editTime) ?? Date()
                                    
                                    // 即座にスケジュールを更新してisUsingAlternativeTaskをfalseに
                                    var updatedSchedule = currentSchedule
                                    updatedSchedule.isUsingAlternativeTask = false
                                    updatedSchedule.title = originalTitle
                                    updatedSchedule.duration = originalDuration
                                    updatedSchedule.color = currentSchedule.originalColor ?? currentSchedule.color
                                    print("[DEBUG] 更新されたスケジュール - isUsingAlternativeTask: \(updatedSchedule.isUsingAlternativeTask)")
                                    print("[DEBUG] 更新されたスケジュール - title: \(updatedSchedule.title)")
                                    currentSchedule = updatedSchedule
                                    onUpdate(updatedSchedule)
                                } else {
                                    print("[DEBUG] エラー: originalTitle または originalDuration が nil")
                                    print("[DEBUG] フォールバック: 代替タスクの情報を使用して本来のタスクに戻す")
                                    
                                    // フォールバック処理: 代替タスクの情報から本来のタスクを推測
                                    if let altTask = alternativeTask {
                                        // 代替タスクの情報をクリアして、元のタスクに戻す
                                        editTitle = altTask.title  // 一時的に代替タスクのタイトルを使用
                                        editDuration = altTask.duration
                                        
                                        // 色情報も代替タスクの色を使用
                                        if altTask.color.contains("-") {
                                            let hexes = altTask.color.split(separator: "-").map { String($0) }
                                            if hexes.count == 2 {
                                                gradientColor1 = Color(hex: hexes[0]) ?? .red
                                                gradientColor2 = Color(hex: hexes[1]) ?? .blue
                                                colorInputMode = .endTime
                                            }
                                        } else {
                                            editColor = Color(hex: altTask.color) ?? .blue
                                            colorInputMode = .duration
                                        }
                                        
                                        // スケジュールを更新
                                        var updatedSchedule = currentSchedule
                                        updatedSchedule.isUsingAlternativeTask = false
                                        updatedSchedule.title = altTask.title
                                        updatedSchedule.duration = altTask.duration
                                        updatedSchedule.color = altTask.color
                                        print("[DEBUG] フォールバック更新 - isUsingAlternativeTask: \(updatedSchedule.isUsingAlternativeTask)")
                                        print("[DEBUG] フォールバック更新 - title: \(updatedSchedule.title)")
                                        currentSchedule = updatedSchedule
                                        onUpdate(updatedSchedule)
                                    }
                                }
                            } else {
                                // 代替タスクを使用
                                print("[DEBUG] 代替タスクを使用処理開始")
                                if let altTask = alternativeTask, !altTask.title.isEmpty {
                                    print("[DEBUG] 代替タスク情報 - title: \(altTask.title), duration: \(altTask.duration)")
                                    
                                    // 元のタスクの情報を保存（まだ保存されていない場合のみ）
                                    if currentSchedule.originalTitle == nil {
                                        print("[DEBUG] 元のタスク情報を保存")
                                        var updatedSchedule = currentSchedule
                                        updatedSchedule.originalTitle = currentSchedule.title
                                        updatedSchedule.originalDuration = currentSchedule.duration
                                        updatedSchedule.originalColor = currentSchedule.color
                                        currentSchedule = updatedSchedule
                                        onUpdate(updatedSchedule)
                                    }
                                    
                                    editTitle = altTask.title
                                    editDuration = altTask.duration
                                    
                                    // 代替タスクの色情報を反映
                                    if altTask.color.contains("-") {
                                        // グラデーション色の場合
                                        let hexes = altTask.color.split(separator: "-").map { String($0) }
                                        if hexes.count == 2 {
                                            gradientColor1 = Color(hex: hexes[0]) ?? .red
                                            gradientColor2 = Color(hex: hexes[1]) ?? .blue
                                            colorInputMode = .endTime
                                        }
                                    } else {
                                        // 単色の場合
                                        editColor = Color(hex: altTask.color) ?? .blue
                                        colorInputMode = .duration
                                    }
                                    
                                    // 代替タスクの終了時間も更新
                                    altEndTime = Calendar.current.date(byAdding: .minute, value: altTask.duration, to: editTime) ?? Date()
                                    
                                    // 即座にスケジュールを更新してisUsingAlternativeTaskをtrueに
                                    var updatedSchedule = currentSchedule
                                    updatedSchedule.isUsingAlternativeTask = true
                                    updatedSchedule.title = altTask.title
                                    updatedSchedule.duration = altTask.duration
                                    updatedSchedule.color = altTask.color
                                    print("[DEBUG] 更新されたスケジュール - isUsingAlternativeTask: \(updatedSchedule.isUsingAlternativeTask)")
                                    print("[DEBUG] 更新されたスケジュール - title: \(updatedSchedule.title)")
                                    currentSchedule = updatedSchedule
                                    onUpdate(updatedSchedule)
                                } else {
                                    print("[DEBUG] エラー: alternativeTaskがnilまたは空")
                                }
                            }
                        }) {
                            HStack {
                                Image(systemName: (alternativeTask?.title == editTitle) ? "arrow.uturn.left" : "arrow.triangle.2.circlepath")
                                Text((alternativeTask?.title == editTitle) ? "本来のタスクに戻す" : "代替タスクを使用")
                            }
                            .font(.custom("Poppins-Medium", size: 16))
                            .foregroundColor(Color(hex: "2A0800"))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                        }
                        .disabled((alternativeTask?.title != editTitle) && (alternativeTask?.title.isEmpty ?? true))
                        .opacity(((alternativeTask?.title != editTitle) && (alternativeTask?.title.isEmpty ?? true)) ? 0.5 : 1.0)
                    }
                    .padding()
                    .background(Color.white)
                    .cornerRadius(20)
                    .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 4)
                    .padding(.horizontal, 24)
                
                    VStack(alignment: .leading, spacing: 16) {
                        Text("色")
                            .font(.custom("Poppins-Medium", size: 16))
                            .foregroundColor(Color(hex: "2A0800"))
                        
                        Picker("色モード", selection: $colorInputMode) {
                            Text("単色").tag(TaskCardView.DurationInputMode.duration)
                            Text("グラデーション").tag(TaskCardView.DurationInputMode.endTime)
                        }
                        .pickerStyle(SegmentedPickerStyle())
                        .accentColor(Color(hex: "2A0800"))
                        
                        if colorInputMode == .duration {
                            // 単色モード
                            ColorPicker("色を選択", selection: $editColor, supportsOpacity: false)
                                .accentColor(Color(hex: "2A0800"))
                        } else {
                            // グラデーションモード
                            VStack(alignment: .leading, spacing: 8) {
                                ColorPicker("開始色", selection: $gradientColor1, supportsOpacity: false)
                                    .accentColor(Color(hex: "2A0800"))
                                ColorPicker("終了色", selection: $gradientColor2, supportsOpacity: false)
                                    .accentColor(Color(hex: "2A0800"))
                                Text("グラデーションプレビュー:")
                                    .font(.custom("Poppins-Regular", size: 14))
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(LinearGradient(gradient: Gradient(colors: [gradientColor1, gradientColor2]), startPoint: .leading, endPoint: .trailing))
                                    .frame(height: 32)
                            }
                        }
                    }
                    .padding()
                    .background(Color.white)
                    .cornerRadius(20)
                    .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 4)
                    .padding(.horizontal, 24)
                
                    // テンプレート
                    VStack(alignment: .leading, spacing: 16) {
                        Button(action: {
                            // 色の取得処理
                            let colorString: String
                            if colorInputMode == .duration {
                                colorString = editColor.toHexString()
                            } else {
                                colorString = gradientColor1.toHexString() + "-" + gradientColor2.toHexString()
                            }
                            
                            let template = TaskTemplate(
                                title: editTitle,
                                duration: editDuration,
                                memo: statusMemo,
                                color: colorString,
                                startTime: editTime
                            )
                            
                            // 同じタイトルのテンプレートが既に存在するかチェック
                            let existingTemplate = taskTemplateManager.templates.first { $0.title == editTitle }
                            if let existing = existingTemplate {
                                // 重複する場合は確認ダイアログを表示
                                pendingTemplate = template
                                showDuplicateTemplateAlert = true
                            } else {
                                // 重複しない場合は直接保存
                            taskTemplateManager.saveTemplate(template)
                            showSaveSuccessAlert = true
                            }
                        }) {
                            HStack {
                                Image(systemName: "square.and.arrow.down")
                                Text("タスクテンプレートとして保存")
                            }
                            .font(.custom("Poppins-Medium", size: 16))
                            .foregroundColor(Color(hex: "2A0800"))
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .padding()
                    .background(Color.white)
                    .cornerRadius(20)
                    .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 4)
                    .padding(.horizontal, 24)
                
                    // 削除ボタン
                    VStack {
                        Button(action: onDelete) {
                            HStack {
                                Image(systemName: "trash")
                                Text("この予定を削除")
                            }
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .background(Color.red)
                            .cornerRadius(22)
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 32)
                    .padding(.top, 32)
                }
                .padding(.bottom, 120) // ボタン分の余白
            }
            
            // 固定ボタンエリア（下部に固定）
            VStack(spacing: 0) {
                HStack(spacing: 24) {
                    Button(action: {
                        // 元の値に戻す
                        editDuration = originalDuration
                        endTime = originalEndTime
                        onCancel()
                    }) {
                        Text("キャンセル")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .background(Color(hex: "2A0800"))
                            .cornerRadius(22)
                    }
                    Button(action: {
                        var updated = currentSchedule
                        
                        // 代替タスクを使用する場合の処理
                        if !currentSchedule.isUsingAlternativeTask && 
                           editTitle != currentSchedule.title || editDuration != currentSchedule.duration {
                            // 初回で代替タスクを使用する場合、元の情報を保存
                            if updated.originalTitle == nil {
                                updated.originalTitle = currentSchedule.title
                                updated.originalDuration = currentSchedule.duration
                                updated.originalColor = currentSchedule.color
                            }
                            // 代替タスクを使用している状態に変更
                            if let altTask = alternativeTask, 
                               editTitle == altTask.title && editDuration == altTask.duration {
                                updated.isUsingAlternativeTask = true
                            }
                        } else if currentSchedule.isUsingAlternativeTask {
                            // 本来のタスクに戻す場合 - UI状態に基づいて判定
                            let isCurrentlyShowingAlternativeTask = alternativeTask?.title == editTitle
                            print("[DEBUG] 保存処理 - currentSchedule.isUsingAlternativeTask: \(currentSchedule.isUsingAlternativeTask)")
                            print("[DEBUG] 保存処理 - isCurrentlyShowingAlternativeTask: \(isCurrentlyShowingAlternativeTask)")
                            print("[DEBUG] 保存処理 - alternativeTask?.title: \(alternativeTask?.title ?? "nil")")
                            print("[DEBUG] 保存処理 - editTitle: \(editTitle)")
                            
                            updated.isUsingAlternativeTask = isCurrentlyShowingAlternativeTask
                            
                            // 本来のタスクに戻す場合、originalColorを復元
                            if !isCurrentlyShowingAlternativeTask {
                                print("[DEBUG] 保存処理 - 本来のタスクに戻す、色を復元")
                                updated.color = currentSchedule.originalColor ?? currentSchedule.color
                            }
                        }
                        
                        updated.title = editTitle
                        updated.time = editTime
                        updated.duration = editDuration
                        
                        // 色の保存処理
                        if colorInputMode == .duration {
                            updated.color = editColor.toHexString()
                        } else {
                            updated.color = gradientColor1.toHexString() + "-" + gradientColor2.toHexString()
                        }
                        
                        updated.status = selectedStatus
                        updated.statusMemo = statusMemo
                        updated.alternativeTask = alternativeTask
                        updated.actualStartTime = actualStartTime
                        updated.actualEndTime = actualEndTime
                        
                        // 代替タスクがテンプレートから作成された場合、使用回数を記録
                        if let altTask = alternativeTask, let templateId = altTask.templateId {
                            taskTemplateManager.recordTemplateUsage(templateId: templateId)
                        }
                        
                        // 古い通知を削除してから新しい通知を設定
                        NotificationManager.shared.removeTaskNotification(schedule: currentSchedule)
                        NotificationManager.shared.scheduleTaskNotification(schedule: updated)
                        
                        onSave(updated)
                    }) {
                        Text("保存")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .background(Color(hex: "2A0800"))
                            .cornerRadius(22)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 24)
            }
            .background(Color(hex: "D4E1E8")!.opacity(0.95).ignoresSafeArea(edges: .bottom))
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .onAppear {
            selectedStatus = schedule.status
            editTitle = schedule.title
            
            // 代替タスクの終了時間初期化
            if let altTask = alternativeTask {
                altEndTime = Calendar.current.date(byAdding: .minute, value: altTask.duration, to: editTime) ?? Date()
            } else {
                altEndTime = Calendar.current.date(byAdding: .minute, value: 30, to: editTime) ?? Date()
            }
            
            // グラデーション色の再初期化
            let colorString = schedule.color
            if colorString.contains("-") {
                let hexes = colorString.split(separator: "-").map { String($0) }
                if hexes.count == 2 {
                    gradientColor1 = Color(hex: hexes[0]) ?? .red
                    gradientColor2 = Color(hex: hexes[1]) ?? .blue
                    colorInputMode = .endTime
                }
            }
        }
        .onDisappear {
            // 画面が閉じられる時に元の値に戻す
            editDuration = originalDuration
            endTime = originalEndTime
        }
        .onChange(of: schedule.status) { newStatus in
            selectedStatus = newStatus
        }
        .onChange(of: editTime) { newTime in
            // タスクの開始時間が変更されたら、代替タスクの終了時間も更新
            if let altTask = alternativeTask {
                altEndTime = Calendar.current.date(byAdding: .minute, value: altTask.duration, to: newTime) ?? Date()
            } else {
                altEndTime = Calendar.current.date(byAdding: .minute, value: 30, to: newTime) ?? Date()
            }
        }
        .alert("テンプレート名の重複", isPresented: $showDuplicateTemplateAlert) {
            Button("はい") {
                if let template = pendingTemplate {
                    taskTemplateManager.saveTemplate(template)
                    showSaveSuccessAlert = true
                }
                pendingTemplate = nil
                showDuplicateTemplateAlert = false
            }
            Button("いいえ", role: .cancel) {
                pendingTemplate = nil
                showDuplicateTemplateAlert = false
            }
        } message: {
            Text("すでに「\(editTitle)」というタスクはタスクテンプレートに保存されていますが、このタスク名でよろしいですか？")
        }
        .sheet(isPresented: $showWeeklyTodoSheet) {
            WeeklyTodoSelectionView(
                todoManager: weeklyTodoManager,
                onSelect: { todo in
                    // 今週のToDoの内容を代替タスクに反映
                    if alternativeTask == nil {
                        alternativeTask = AlternativeTask(title: todo.title, duration: todo.duration, memo: "今週のToDoから追加")
                    } else {
                        alternativeTask?.title = todo.title
                        alternativeTask?.duration = todo.duration
                        alternativeTask?.memo = "今週のToDoから追加"
                    }
                    showWeeklyTodoSheet = false
                }
            )
        }
        .sheet(isPresented: $showTaskTemplateSheet) {
            TaskTemplateSelectionView(
                templateManager: taskTemplateManager,
                onSelect: { template in
                    // テンプレートの内容を代替タスクに反映
                    if alternativeTask == nil {
                        alternativeTask = AlternativeTask(title: template.title, duration: template.duration, memo: template.memo, templateId: template.id, color: template.color)
                    } else {
                        alternativeTask?.title = template.title
                        alternativeTask?.duration = template.duration
                        alternativeTask?.memo = template.memo
                        alternativeTask?.templateId = template.id
                        alternativeTask?.color = template.color
                    }
                    showTaskTemplateSheet = false
                },
                showAddButton: false,
                enableEdit: false
            )
        }
           }
    }

struct ScheduleEditView: View {
    var schedule: Schedule?
    let date: Date
    var onSave: (Schedule?) -> Void
    @Environment(\.dismiss) var dismiss
    @State private var title: String = ""
    @State private var time: Date
    @State private var duration: Int = 30
    @State private var memo: String = ""
    @State private var alternativeTask: AlternativeTask?
    @State private var showTaskTemplateSheet = false
    @State private var showWeeklyTodoSheet = false
    @State private var showMainTaskTemplateSheet = false
    @State private var showMainTaskWeeklyTodoSheet = false
    @StateObject private var taskTemplateManager = TaskTemplateManager.shared
    @StateObject private var weeklyTodoManager = WeeklyTodoManager.shared
    @State private var selectedColor: Color = .blue
    @State private var colorMode: Int = 0
    @State private var gradientColor1: Color = .red
    @State private var gradientColor2: Color = .blue
    @State private var editTime: Date
    @State private var editDuration: Int
    @State private var editColor: Color
    @State private var durationInputMode: DurationInputMode = .duration
    @State private var endTime: Date
    @State private var showSaveTemplateSuccessAlert = false
    @State private var showDuplicateTemplateAlert = false
    @State private var pendingTemplate: TaskTemplate?
    @State private var showDeleteAlert = false
    @State private var altDurationInputMode: DurationInputMode = .duration
    @State private var altEndTime: Date = Date()
    
    // 時間と分を別々に管理する変数
    @State private var durationHours: Int = 0
    @State private var durationMinutes: Int = 30
    
    // 代替タスク用の時間と分を別々に管理する変数
    @State private var altDurationHours: Int = 0
    @State private var altDurationMinutes: Int = 30
    
    // 元の値を保存するための変数
    @State private var originalDuration: Int
    @State private var originalEndTime: Date
    
    private var scheduleEndTimeString: String {
        let endTime = Calendar.current.date(byAdding: .minute, value: duration, to: time) ?? time
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: endTime)
    }
    
    enum DurationInputMode: String, CaseIterable, Identifiable {
        case duration = "所要時間を設定"
        case endTime = "終了時間を設定"
        var id: String { self.rawValue }
    }
    
    init(schedule: Schedule?, date: Date, onSave: @escaping (Schedule?) -> Void) {
        self.schedule = schedule
        self.date = date
        self.onSave = onSave
        _title = State(initialValue: schedule?.title ?? "")
        // 時刻の初期化を修正
        let defaultTime: Date
        if let existingTime = schedule?.time {
            defaultTime = existingTime
        } else {
            // 新規作成の場合、指定された日付の9:00に設定
            let calendar = Calendar.current
            let startOfDay = calendar.startOfDay(for: date)
            defaultTime = calendar.date(byAdding: .hour, value: 9, to: startOfDay) ?? date
        }
        _time = State(initialValue: defaultTime)
        _duration = State(initialValue: schedule?.duration ?? 30)
        _memo = State(initialValue: schedule?.memo ?? "")
        _alternativeTask = State(initialValue: schedule?.alternativeTask)
        
        // 既存の色を正しく読み込み
        let existingColor = schedule?.color ?? "#007AFF"
        print("[ScheduleEditView init] 読み込んだ色: '\(existingColor)'")
        if existingColor.contains("-") {
            // グラデーション色
            let hexes = existingColor.split(separator: "-").map { String($0) }
            if hexes.count == 2 {
                _colorMode = State(initialValue: 1)
                _gradientColor1 = State(initialValue: Color(hex: hexes[0]) ?? .red)
                _gradientColor2 = State(initialValue: Color(hex: hexes[1]) ?? .blue)
                _selectedColor = State(initialValue: .blue)
                print("[ScheduleEditView init] グラデーションモード: \(hexes[0]) - \(hexes[1])")
            } else {
                _colorMode = State(initialValue: 0)
                _selectedColor = State(initialValue: Color(hex: "#007AFF") ?? .blue)
                print("[ScheduleEditView init] 単色モード（グラデーション解析失敗）: \(existingColor)")
            }
        } else {
            // 単色
            _colorMode = State(initialValue: 0)
            _selectedColor = State(initialValue: Color(hex: existingColor) ?? .blue)
            print("[ScheduleEditView init] 単色モード: \(existingColor)")
        }
        // 追加: 編集用State初期化
        _editTime = State(initialValue: defaultTime)
        _editDuration = State(initialValue: schedule?.duration ?? 30)
        _editColor = State(initialValue: Color(hex: schedule?.color ?? "#007AFF") ?? .blue)
        
        // endTimeの初期化
        let duration = schedule?.duration ?? 30
        _endTime = State(initialValue: Calendar.current.date(byAdding: .minute, value: duration, to: defaultTime) ?? defaultTime)
        
        // 元の値を保存
        _originalDuration = State(initialValue: schedule?.duration ?? 30)
        _originalEndTime = State(initialValue: Calendar.current.date(byAdding: .minute, value: duration, to: defaultTime) ?? defaultTime)
        
        // 時間と分を初期化
        let initialDuration = schedule?.duration ?? 30
        _durationHours = State(initialValue: initialDuration / 60)
        _durationMinutes = State(initialValue: initialDuration % 60)
        
        // 代替タスク用の時間と分を初期化
        let altDuration = schedule?.alternativeTask?.duration ?? 30
        _altDurationHours = State(initialValue: altDuration / 60)
        _altDurationMinutes = State(initialValue: altDuration % 60)
        
        // 代替タスクの終了時間初期化
        if let altTask = schedule?.alternativeTask {
            _altEndTime = State(initialValue: Calendar.current.date(byAdding: .minute, value: altTask.duration, to: defaultTime) ?? defaultTime)
        } else {
            _altEndTime = State(initialValue: Calendar.current.date(byAdding: .minute, value: 30, to: defaultTime) ?? defaultTime)
        }
    }
    
    var body: some View {
        ZStack {
            let backgroundColor = Color(hex: "D4E1E8")!
            backgroundColor.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 24) {
                    // 基本情報カード
                    VStack(alignment: .leading, spacing: 16) {
                        // タイトルを白いカードの外に出す
                        if schedule == nil {
                            Text("タスクを追加")
                                .font(.system(size: 28, weight: .bold))
                                .foregroundColor(Color(hex: "2A0800"))
                                .frame(maxWidth: .infinity, alignment: .center)
                                .padding(.top, 32)
                                .padding(.bottom, 8)
                        } else {
                            Text("タスクを編集")
                                .font(.system(size: 28, weight: .bold))
                                .foregroundColor(Color(hex: "2A0800"))
                                .frame(maxWidth: .infinity, alignment: .center)
                                .padding(.top, 32)
                                .padding(.bottom, 8)
                        }
                        // ここから白いカード部分
                        ScrollView {
                            VStack(spacing: 24) {
                                // 基本情報カード
                                VStack(alignment: .leading, spacing: 16) {
                                    if schedule == nil {
                                        // 今週のToDoから選択ボタン
                                        Button(action: { showMainTaskWeeklyTodoSheet = true }) {
                                            HStack {
                                                Image(systemName: "star.fill")
                                                    .foregroundColor(Color(hex: "2A0800"))
                                                Text("今週のToDoから選択")
                                                    .font(.custom("Poppins-Medium", size: 16))
                                                    .foregroundColor(Color(hex: "2A0800"))
                                            }
                                        }
                                        
                                        // タスクテンプレートから選択ボタン
                                        Button(action: { showMainTaskTemplateSheet = true }) {
                                            HStack {
                                                Image(systemName: "list.bullet.clipboard")
                                                    .foregroundColor(Color(hex: "2A0800"))
                                                Text("タスクテンプレートから選択")
                                                    .font(.custom("Poppins-Medium", size: 16))
                                                    .foregroundColor(Color(hex: "2A0800"))
                                            }
                                        }
                                    }
                                    TextField("タイトル", text: $title)
                                        .font(.custom("Poppins-Regular", size: 18))
                                        .foregroundColor(Color(hex: "2A0800"))
                                        .padding(10)
                                        .background(Color(.systemGray6))
                                        .cornerRadius(10)
                                    HStack {
                                        Text("時間")
                                            .font(.custom("Poppins-Medium", size: 16))
                                            .foregroundColor(Color(hex: "2A0800"))
                                        Spacer()
                                        DatePicker("", selection: $time, displayedComponents: .hourAndMinute)
                                            .labelsHidden()
                                            .accentColor(Color(hex: "2A0800"))
                                    }
                                    .onChange(of: time) { newTime in
                                        // 開始時間が変更されたら終了時間も更新
                                        endTime = Calendar.current.date(byAdding: .minute, value: duration, to: newTime) ?? newTime
                            // 代替タスクの終了時間も更新
                            if let altTask = alternativeTask {
                                altEndTime = Calendar.current.date(byAdding: .minute, value: altTask.duration, to: newTime) ?? newTime
                            } else {
                                altEndTime = Calendar.current.date(byAdding: .minute, value: 30, to: newTime) ?? newTime
                            }
                                    }
                                    Picker("入力方法", selection: $durationInputMode) {
                                        ForEach(DurationInputMode.allCases) { mode in
                                            Text(mode.rawValue).tag(mode)
                                        }
                                    }
                                    .pickerStyle(SegmentedPickerStyle())
                                    .accentColor(Color(hex: "2A0800"))
                                    
                                    if durationInputMode == .duration {
                                    HStack {
                                        Text("所要時間:")
                                            .font(.custom("Poppins-Medium", size: 16))
                                            .foregroundColor(Color(hex: "2A0800"))
                                        Spacer()
                                    }
                                    
                                    HStack(spacing: 24) {
                                        DurationPicker(
                                            selection: Binding(
                                                get: { durationHours * 60 + durationMinutes },
                                                set: { 
                                                    durationHours = $0 / 60
                                                    durationMinutes = $0 % 60
                                                }
                                            ),
                                            label: "所要時間"
                                        )
                                    }
                                    .onChange(of: durationHours) { _ in
                                        duration = durationHours * 60 + durationMinutes
                                    }
                                    .onChange(of: durationMinutes) { _ in
                                        duration = durationHours * 60 + durationMinutes
                                        }
                                        
                                        HStack {
                                            Text("終了時間:")
                                                .font(.custom("Poppins-Medium", size: 16))
                                                .foregroundColor(Color(hex: "2A0800"))
                                            Spacer()
                                            Text(scheduleEndTimeString)
                                                .font(.custom("Poppins-Medium", size: 16))
                                                .foregroundColor(Color(hex: "2A0800"))
                                        }
                                    } else {
                                        HStack {
                                            Text("終了時間:")
                                                .font(.custom("Poppins-Medium", size: 16))
                                                .foregroundColor(Color(hex: "2A0800"))
                                            DatePicker("", selection: $endTime, displayedComponents: .hourAndMinute)
                                            .labelsHidden()
                                            .accentColor(Color(hex: "2A0800"))
                                        }
                                        .onChange(of: endTime) { newEnd in
                                            let cal = Calendar.current
                                            let diff = cal.dateComponents([.minute], from: time, to: newEnd).minute ?? 0
                                            duration = max(5, diff)
                                        }
                                    }
                                    TextField("メモ", text: $memo)
                                        .font(.custom("Poppins-Regular", size: 16))
                                        .foregroundColor(Color(hex: "2A0800"))
                                        .padding(10)
                                        .background(Color(.systemGray6))
                                        .cornerRadius(10)
                                }
                                .padding()
                                .background(Color.white)
                                .cornerRadius(20)
                                .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 4)
                                .padding(.horizontal, 24)
                                // 色カード
                                VStack(alignment: .leading, spacing: 16) {
                                    Text("色")
                                        .font(.custom("Poppins-Medium", size: 16))
                                        .foregroundColor(Color(hex: "2A0800"))
                                    Picker("色モード", selection: $colorMode) {
                                        Text("単色").tag(0)
                                        Text("グラデーション").tag(1)
                                }
                                .pickerStyle(SegmentedPickerStyle())
                                    .accentColor(Color(hex: "2A0800"))
                                    if colorMode == 0 {
                                        ColorPicker("色を選択", selection: $selectedColor, supportsOpacity: false)
                                            .accentColor(Color(hex: "2A0800"))
                                    } else {
                                        VStack(alignment: .leading, spacing: 8) {
                                            ColorPicker("開始色", selection: $gradientColor1, supportsOpacity: false)
                                                .accentColor(Color(hex: "2A0800"))
                                            ColorPicker("終了色", selection: $gradientColor2, supportsOpacity: false)
                                                .accentColor(Color(hex: "2A0800"))
                                            Text("グラデーションプレビュー:")
                                                .font(.custom("Poppins-Regular", size: 14))
                                            RoundedRectangle(cornerRadius: 8)
                                                .fill(LinearGradient(gradient: Gradient(colors: [gradientColor1, gradientColor2]), startPoint: .leading, endPoint: .trailing))
                                                .frame(height: 32)
                                        }
                                    }
                                }
                                .padding()
                                .background(Color.white)
                                .cornerRadius(20)
                                .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 4)
                                .padding(.horizontal, 24)
                                // 代替タスクカード
                                VStack(alignment: .leading, spacing: 16) {
                                    Text("代替タスク")
                                        .font(.custom("Poppins-Medium", size: 16))
                                        .foregroundColor(Color(hex: "2A0800"))
                                    
                                    // 今週のToDoから選択ボタン
                                    Button(action: { showWeeklyTodoSheet = true }) {
                                        HStack {
                                            Image(systemName: "star.fill")
                                                .foregroundColor(Color(hex: "2A0800"))
                                            Text("今週のToDoから選択")
                                                .font(.custom("Poppins-Medium", size: 16))
                                                .foregroundColor(Color(hex: "2A0800"))
                                        }
                                        .padding(10)
                                        .background(Color(.systemGray6))
                                        .cornerRadius(10)
                                    }
                                    
                                    // タスクテンプレートから選択ボタン
                                    Button(action: { showTaskTemplateSheet = true }) {
                                        HStack {
                                            Image(systemName: "list.bullet.clipboard")
                                                .foregroundColor(Color(hex: "2A0800"))
                                            Text("タスクテンプレートから選択")
                                                .font(.custom("Poppins-Medium", size: 16))
                                                .foregroundColor(Color(hex: "2A0800"))
                                        }
                                        .padding(10)
                                        .background(Color(.systemGray6))
                                        .cornerRadius(10)
                                    }
                                    
                                    // 直接編集UI
                                    TextField("タイトル", text: Binding(
                                        get: { alternativeTask?.title ?? "" },
                                        set: { newValue in
                                            if alternativeTask == nil {
                                                alternativeTask = AlternativeTask(title: newValue)
                                            } else {
                                                alternativeTask?.title = newValue
                                            }
                                        }
                                    ))
                                    .font(.custom("Poppins-Regular", size: 18))
                                            .foregroundColor(Color(hex: "2A0800"))
                                    .padding(10)
                                    .background(Color(.systemGray6))
                                    .cornerRadius(10)
                                    Picker("代替タスク入力方法", selection: $altDurationInputMode) {
                                        ForEach(DurationInputMode.allCases) { mode in
                                            Text(mode.rawValue).tag(mode)
                                        }
                                    }
                                    .pickerStyle(SegmentedPickerStyle())
                                    .accentColor(Color(hex: "2A0800"))
                                    
                                    HStack {
                                        Text("所要時間:")
                                            .font(.custom("Poppins-Medium", size: 16))
                                            .foregroundColor(Color(hex: "2A0800"))
                                        Spacer()
                                        if altDurationInputMode == .endTime {
                                            let duration = alternativeTask?.duration ?? 30
                                            let hours = duration / 60
                                            let minutes = duration % 60
                                            Text(hours > 0 ? "\(hours)時間\(minutes)分" : "\(minutes)分")
                                                .font(.custom("Poppins-Medium", size: 16))
                                                .foregroundColor(Color(hex: "2A0800"))
                                        }
                                    }
                                    
                                    if altDurationInputMode == .duration {
                                        HStack(spacing: 24) {
                                            DurationPicker(
                                                selection: Binding(
                                                    get: { altDurationHours * 60 + altDurationMinutes },
                                                    set: { 
                                                        altDurationHours = $0 / 60
                                                        altDurationMinutes = $0 % 60
                                                    }
                                                ),
                                                label: "所要時間"
                                            )
                                        }
                                        .onChange(of: altDurationHours) { _ in
                                            let newDuration = altDurationHours * 60 + altDurationMinutes
                                                        if alternativeTask == nil {
                                                            alternativeTask = AlternativeTask(title: "", duration: newDuration)
                                    } else {
                                                            alternativeTask?.duration = newDuration
                                                        }
                                                        // 終了時間も更新
                                                        altEndTime = Calendar.current.date(byAdding: .minute, value: newDuration, to: time) ?? Date()
                                                    }
                                        .onChange(of: altDurationMinutes) { _ in
                                            let newDuration = altDurationHours * 60 + altDurationMinutes
                                                        if alternativeTask == nil {
                                                            alternativeTask = AlternativeTask(title: "", duration: newDuration)
                                                        } else {
                                                            alternativeTask?.duration = newDuration
                                                        }
                                                        // 終了時間も更新
                                                        altEndTime = Calendar.current.date(byAdding: .minute, value: newDuration, to: time) ?? Date()
                                        }
                                    } else {
                                        HStack {
                                            Text("終了時間:")
                                                .font(.custom("Poppins-Medium", size: 16))
                                        .foregroundColor(Color(hex: "2A0800"))
                                            DatePicker("", selection: $altEndTime, displayedComponents: .hourAndMinute)
                                            .labelsHidden()
                                            .accentColor(Color(hex: "2A0800"))
                                        }
                                        .onChange(of: altEndTime) { newEnd in
                                            // タスクの開始時刻を基準として代替タスクの所要時間を計算
                                            let cal = Calendar.current
                                            let diff = cal.dateComponents([.minute], from: time, to: newEnd).minute ?? 0
                                            let newDuration = max(5, diff)
                                            
                                            if alternativeTask == nil {
                                                alternativeTask = AlternativeTask(title: "", duration: newDuration)
                                            } else {
                                                alternativeTask?.duration = newDuration
                                            }
                                        }
                                    }
                                    TextField("メモ", text: Binding(
                                        get: { alternativeTask?.memo ?? "" },
                                        set: { newValue in
                                            if alternativeTask == nil {
                                                alternativeTask = AlternativeTask(title: "", memo: newValue)
                                            } else {
                                                alternativeTask?.memo = newValue
                                            }
                                        }
                                    ))
                                    .font(.custom("Poppins-Regular", size: 16))
                                    .foregroundColor(Color(hex: "2A0800"))
                                    .padding(10)
                                    .background(Color(.systemGray6))
                                    .cornerRadius(10)
                                }
                                .padding()
                                .background(Color.white)
                                .cornerRadius(20)
                                .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 4)
                                .padding(.horizontal, 24)
                                // タスクテンプレートとして保存ボタン
                                VStack(alignment: .leading, spacing: 16) {
                                    Button(action: {
                                        let colorString: String
                                        if colorMode == 0 {
                                            colorString = selectedColor.toHexString()
                                        } else {
                                            colorString = (gradientColor1.toHexString()) + "-" + (gradientColor2.toHexString())
                                        }
                                        
                                        let template = TaskTemplate(
                                            title: title,
                                            duration: duration,
                                            memo: memo,
                                            color: colorString,
                                            startTime: time
                                        )
                                        
                                        // 同じタイトルのテンプレートが既に存在するかチェック
                                        let existingTemplate = taskTemplateManager.templates.first { $0.title == title }
                                        if let existing = existingTemplate {
                                            // 重複する場合は確認ダイアログを表示
                                            pendingTemplate = template
                                            showDuplicateTemplateAlert = true
                                        } else {
                                            // 重複しない場合は直接保存
                                            taskTemplateManager.saveTemplate(template)
                                            showSaveTemplateSuccessAlert = true
                                        }
                                    }) {
                                        HStack {
                                            Image(systemName: "square.and.arrow.down")
                                            Text("タスクテンプレートとして保存")
                                        }
                                        .font(.custom("Poppins-Medium", size: 16))
                                        .foregroundColor(Color(hex: "2A0800"))
                                .frame(maxWidth: .infinity)
                                    }
                                    .disabled(title.isEmpty)
                                }
                                .padding()
                                .background(Color.white)
                                .cornerRadius(20)
                                .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 4)
                                .padding(.horizontal, 24)
                                Spacer(minLength: 24)
                                // 下部ボタン
                                HStack(spacing: 24) {
                                    Button(action: {
                                        onSave(nil)
                                        dismiss()
                                    }) {
                                        Text("キャンセル")
                                            .font(.system(size: 22, weight: .bold))
                                            .foregroundColor(.white)
                                            .frame(maxWidth: .infinity, minHeight: 56)
                                            .background(Color.red)
                                            .cornerRadius(22)
                                    }
                                    
                                    // 編集モードの場合のみ削除ボタンを表示
                                    if schedule != nil {
                                        Button(action: {
                                            showDeleteAlert = true
                                        }) {
                                            Text("削除")
                                                .font(.system(size: 22, weight: .bold))
                                                .foregroundColor(.white)
                                                .frame(maxWidth: .infinity, minHeight: 56)
                                                .background(Color.red)
                                                .cornerRadius(22)
                                        }
                                    }
                                    
                                    Button(action: {
                                        let colorString: String
                                        if colorMode == 0 {
                                            colorString = selectedColor.toHexString()
                                        } else {
                                            colorString = (gradientColor1.toHexString()) + "-" + (gradientColor2.toHexString())
                                        }
                                        
                                        // シンプルな解決策：タイムゾーンの問題を完全に回避
                                        let timeComponents = Calendar.current.dateComponents([.hour, .minute], from: time)
                                        let hour = timeComponents.hour ?? 9
                                        let minute = timeComponents.minute ?? 0
                                        
                                        // 日付の00:00から指定時刻までの分数を計算
                                        let totalMinutes = hour * 60 + minute
                                        
                                        // 日付の00:00を基準として、分数を加算して時刻を作成
                                        let calendar = Calendar.current
                                        let startOfDay = calendar.startOfDay(for: date)
                                        let finalTime = calendar.date(byAdding: .minute, value: totalMinutes, to: startOfDay) ?? time
                                        
                                        var newSchedule = Schedule(title: title, time: finalTime, duration: duration, memo: memo, color: colorString)
                                        // 編集時は元のIDを保持
                                        if let originalSchedule = schedule {
                                            newSchedule = originalSchedule
                                            newSchedule.title = title
                                            newSchedule.time = finalTime
                                            newSchedule.duration = duration
                                            newSchedule.memo = memo
                                            newSchedule.color = colorString
                                        }
                                        newSchedule.alternativeTask = alternativeTask
                                        
                                        // 編集時は古い通知を削除してから新しい通知を設定
                                        if let originalSchedule = schedule {
                                            NotificationManager.shared.removeTaskNotification(schedule: originalSchedule)
                                        }
                                        
                                        onSave(newSchedule)
                                        
                                        // 新しい通知を設定
                                        NotificationManager.shared.scheduleTaskNotification(schedule: newSchedule)
                                        dismiss()
                                    }) {
                                        Text("保存")
                                            .font(.system(size: 22, weight: .bold))
                                            .foregroundColor(.white)
                                            .frame(maxWidth: .infinity, minHeight: 56)
                                            .background(title.isEmpty ? Color.gray : Color(.darkGray))
                                            .cornerRadius(22)
                                    }
                                    .disabled(title.isEmpty)
                                }
                                .padding(.horizontal, 24)
                                .padding(.bottom, 32)
                            }
                            .padding(.top, 8)
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $showMainTaskWeeklyTodoSheet) {
            WeeklyTodoSelectionView(
                todoManager: weeklyTodoManager,
                onSelect: { todo in
                    // 本来のタスクに反映
                    self.title = todo.title
                    self.duration = todo.duration
                    self.memo = "今週のToDoから追加"
                    
                    // 所要時間ダイヤル用の変数も更新
                    self.durationHours = todo.duration / 60
                    self.durationMinutes = todo.duration % 60
                    
                    self.showMainTaskWeeklyTodoSheet = false
                }
            )
        }
        .sheet(isPresented: $showMainTaskTemplateSheet) {
            TaskTemplateSelectionView(
                templateManager: TaskTemplateManager.shared,
                onSelect: { template in
                    // 本来のタスクに反映
                    self.title = template.title
                    self.duration = template.duration
                    self.memo = template.memo
                    self.selectedColor = Color(hex: template.color) ?? .blue
                    self.colorMode = template.color.contains("-") ? 1 : 0
                    if template.color.contains("-") {
                        let hexes = template.color.split(separator: "-").map { String($0) }
                        if hexes.count == 2 {
                            self.gradientColor1 = Color(hex: hexes[0]) ?? .red
                            self.gradientColor2 = Color(hex: hexes[1]) ?? .blue
                        }
                    }
                    self.time = template.startTime
                    
                    // 所要時間ダイヤル用の変数も更新
                    self.durationHours = template.duration / 60
                    self.durationMinutes = template.duration % 60
                    
                    self.showMainTaskTemplateSheet = false
                },
                showAddButton: false,
                enableEdit: false
            )
        }
        .sheet(isPresented: $showWeeklyTodoSheet) {
            WeeklyTodoSelectionView(
                todoManager: weeklyTodoManager,
                onSelect: { todo in
                    // 代替タスク項目のUIが表示されている場合は代替タスクに反映
                    alternativeTask = AlternativeTask(title: todo.title, duration: todo.duration, memo: "今週のToDoから追加")
                    
                    // 代替タスクの所要時間ダイヤル用の変数も更新
                    self.altDurationHours = todo.duration / 60
                    self.altDurationMinutes = todo.duration % 60
                    
                    self.showWeeklyTodoSheet = false
                }
            )
        }
        .sheet(isPresented: $showTaskTemplateSheet) {
            TaskTemplateSelectionView(
                templateManager: TaskTemplateManager.shared,
                onSelect: { template in
                    // 代替タスク項目のUIが表示されている場合は代替タスクに反映
                    alternativeTask = AlternativeTask(
                        title: template.title,
                        duration: template.duration,
                        memo: template.memo,
                        templateId: template.id,
                        color: template.color
                    )
                    
                    // 代替タスクの所要時間ダイヤル用の変数も更新
                    self.altDurationHours = template.duration / 60
                    self.altDurationMinutes = template.duration % 60
                    
                    self.showTaskTemplateSheet = false
                },
                showAddButton: false,
                enableEdit: false
            )
        }

        .alert("タスクテンプレート", isPresented: $showSaveTemplateSuccessAlert) {
            Button("OK") {
                showSaveTemplateSuccessAlert = false
            }
        } message: {
            Text("「\(title)」をテンプレートとして保存しました")
        }
        .alert("この予定を削除しますか？", isPresented: $showDeleteAlert) {
            Button("削除", role: .destructive) {
                if let scheduleToDelete = schedule {
                    // 通知を削除
                    NotificationManager.shared.removeTaskNotification(schedule: scheduleToDelete)
                    // 削除を実行（nilを返すことで削除を表現）
                    onSave(nil)
                    dismiss()
                }
            }
            Button("キャンセル", role: .cancel) {
                showDeleteAlert = false
            }
        } message: {
            Text("この操作は取り消せません。")
        }
        .alert("テンプレート名の重複", isPresented: $showDuplicateTemplateAlert) {
            Button("はい") {
                if let template = pendingTemplate {
                    taskTemplateManager.saveTemplate(template)
                    showSaveTemplateSuccessAlert = true
                }
                pendingTemplate = nil
                showDuplicateTemplateAlert = false
            }
            Button("いいえ", role: .cancel) {
                pendingTemplate = nil
                showDuplicateTemplateAlert = false
            }
        } message: {
            Text("すでに「\(title)」というタスクはタスクテンプレートに保存されていますが、このタスク名でよろしいですか？")
        }
        .onDisappear {
            // 画面が閉じられる時に元の値に戻す
            duration = originalDuration
            endTime = originalEndTime
        }
    }
}

struct TaskTemplateEditSheet: View {
    @State private var title: String = ""
    @State private var duration: Int = 30
    @State private var memo: String = ""
    @State private var selectedColor: Color = .blue
    @State private var startTime: Date = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var colorMode: Int = 0
    @State private var gradientColor1: Color = .red
    @State private var gradientColor2: Color = .blue
    @State private var durationInputMode: DurationInputMode = .duration
    @State private var endTime: Date = Calendar.current.date(bySettingHour: 9, minute: 30, second: 0, of: Date()) ?? Date()
    @Environment(\.dismiss) var dismiss
    let onSave: (TaskTemplate) -> Void
    let onCancel: () -> Void
    let editingTemplate: TaskTemplate?
    
    init(editingTemplate: TaskTemplate? = nil, onSave: @escaping (TaskTemplate) -> Void, onCancel: @escaping () -> Void) {
        self.editingTemplate = editingTemplate
        self.onSave = onSave
        self.onCancel = onCancel
        
        // 初期値を設定
        if let template = editingTemplate {
            _title = State(initialValue: template.title)
            _duration = State(initialValue: template.duration)
            _memo = State(initialValue: template.memo)
            _startTime = State(initialValue: template.startTime)
            _durationInputMode = State(initialValue: .duration) // デフォルトは所要時間設定
            
            // 色の設定
            if template.color.contains("-") {
                _colorMode = State(initialValue: 1)
                let hexes = template.color.split(separator: "-").map { String($0) }
                if hexes.count == 2 {
                    _gradientColor1 = State(initialValue: Color(hex: hexes[0]) ?? .red)
                    _gradientColor2 = State(initialValue: Color(hex: hexes[1]) ?? .blue)
                }
            } else {
                _colorMode = State(initialValue: 0)
                _selectedColor = State(initialValue: Color(hex: template.color) ?? .blue)
            }
            
            // 終了時間を設定
            _endTime = State(initialValue: Calendar.current.date(byAdding: .minute, value: template.duration, to: template.startTime) ?? template.startTime)
        }
    }
    
    enum DurationInputMode: String, CaseIterable, Identifiable {
        case duration = "所要時間を設定"
        case endTime = "終了時間を設定"
        var id: String { self.rawValue }
    }
    
    private var endTimeString: String {
        let endTime = Calendar.current.date(byAdding: .minute, value: duration, to: startTime) ?? startTime
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: endTime)
    }
    
    var body: some View {
        ZStack {
            Color(hex: "D4E1E8")!
                .ignoresSafeArea()
            ScrollView {
                VStack(spacing: 24) {
                    // タイトル
                    Text(editingTemplate != nil ? "タスクテンプレート編集" : "タスクテンプレート作成")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundColor(Color(hex: "2A0800"))
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 32)
                        .padding(.bottom, 8)
                        
                    // 基本情報カード
                    VStack(alignment: .leading, spacing: 16) {
                    TextField("タイトル", text: $title)
                            .font(.custom("Poppins-Regular", size: 18))
                            .foregroundColor(Color(hex: "2A0800"))
                            .padding(10)
                            .background(Color(.systemGray6))
                            .cornerRadius(10)
                    HStack {
                            Text("時間")
                                .font(.custom("Poppins-Medium", size: 16))
                                .foregroundColor(Color(hex: "2A0800"))
                            Spacer()
                            DatePicker("", selection: $startTime, displayedComponents: .hourAndMinute)
                                .labelsHidden()
                                .accentColor(Color(hex: "2A0800"))
                        }
                        .onChange(of: startTime) { newTime in
                            // 開始時間が変更されたら終了時間も更新
                            endTime = Calendar.current.date(byAdding: .minute, value: duration, to: newTime) ?? newTime
                        }
                        Picker("入力方法", selection: $durationInputMode) {
                            ForEach(DurationInputMode.allCases) { mode in
                                Text(mode.rawValue).tag(mode)
                            }
                        }
                        .pickerStyle(SegmentedPickerStyle())
                        .accentColor(Color(hex: "2A0800"))
                        
                        if durationInputMode == .duration {
                        HStack {
                            Text("所要時間:")
                                .font(.custom("Poppins-Medium", size: 16))
                                .foregroundColor(Color(hex: "2A0800"))
                            Spacer()
                                DatePicker("", selection: Binding(
                                    get: {
                                        let calendar = Calendar.current
                                        let components = DateComponents(hour: duration / 60, minute: duration % 60)
                                        return calendar.date(from: components) ?? Date()
                                    },
                                    set: { newDate in
                                        let calendar = Calendar.current
                                        let hour = calendar.component(.hour, from: newDate)
                                        let minute = calendar.component(.minute, from: newDate)
                                        duration = hour * 60 + minute
                                    }
                                ), displayedComponents: .hourAndMinute)
                                .labelsHidden()
                                .accentColor(Color(hex: "2A0800"))
                            }
                            
                            HStack {
                                Text("終了時間:")
                                    .font(.custom("Poppins-Medium", size: 16))
                                    .foregroundColor(Color(hex: "2A0800"))
                                Spacer()
                                Text(endTimeString)
                                    .font(.custom("Poppins-Medium", size: 16))
                                    .foregroundColor(Color(hex: "2A0800"))
                            }
                        } else {
                            HStack {
                                Text("終了時間:")
                                    .font(.custom("Poppins-Medium", size: 16))
                                    .foregroundColor(Color(hex: "2A0800"))
                                DatePicker("", selection: $endTime, displayedComponents: .hourAndMinute)
                                .labelsHidden()
                                .accentColor(Color(hex: "2A0800"))
                            }
                            .onChange(of: endTime) { newEnd in
                                let cal = Calendar.current
                                let diff = cal.dateComponents([.minute], from: startTime, to: newEnd).minute ?? 0
                                duration = max(5, diff)
                            }
                        }
                    TextField("メモ", text: $memo)
                            .font(.custom("Poppins-Regular", size: 16))
                            .foregroundColor(Color(hex: "2A0800"))
                            .padding(10)
                            .background(Color(.systemGray6))
                            .cornerRadius(10)
                    }
                    .padding()
                    .background(Color.white)
                    .cornerRadius(20)
                    .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 4)
                    .padding(.horizontal, 24)
                    
                    // 色カード
                    VStack(alignment: .leading, spacing: 16) {
                        Text("色")
                            .font(.custom("Poppins-Medium", size: 16))
                            .foregroundColor(Color(hex: "2A0800"))
                    Picker("色モード", selection: $colorMode) {
                        Text("単色").tag(0)
                        Text("グラデーション").tag(1)
                    }
                    .pickerStyle(SegmentedPickerStyle())
                        .accentColor(Color(hex: "2A0800"))
                    if colorMode == 0 {
                            ColorPicker("色を選択", selection: $selectedColor, supportsOpacity: false)
                                .accentColor(Color(hex: "2A0800"))
                    } else {
                            VStack(alignment: .leading, spacing: 8) {
                            ColorPicker("開始色", selection: $gradientColor1, supportsOpacity: false)
                                    .accentColor(Color(hex: "2A0800"))
                            ColorPicker("終了色", selection: $gradientColor2, supportsOpacity: false)
                                    .accentColor(Color(hex: "2A0800"))
                            Text("グラデーションプレビュー:")
                                    .font(.custom("Poppins-Regular", size: 14))
                            RoundedRectangle(cornerRadius: 8)
                                    .fill(LinearGradient(gradient: Gradient(colors: [gradientColor1, gradientColor2]), startPoint: .leading, endPoint: .trailing))
                                .frame(height: 32)
                        }
                    }
                }
                    .padding()
                    .background(Color.white)
                    .cornerRadius(20)
                    .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 4)
                    .padding(.horizontal, 24)
                    
                    Spacer(minLength: 24)
                    
                    // 下部ボタン
                    HStack(spacing: 24) {
                        Button(action: {
                    onCancel()
                    dismiss()
                        }) {
                            Text("キャンセル")
                                .font(.system(size: 22, weight: .bold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity, minHeight: 56)
                                .background(Color.red)
                                .cornerRadius(22)
                        }
                        Button(action: {
                    let colorString: String
                    if colorMode == 0 {
                                colorString = selectedColor.toHexString()
                    } else {
                        colorString = (gradientColor1.toHexString()) + "-" + (gradientColor2.toHexString())
                    }
                    
                    let newTemplate = TaskTemplate(
                        id: editingTemplate?.id ?? UUID(),
                        title: title,
                        duration: duration,
                        memo: memo,
                        color: colorString,
                        startTime: startTime
                    )
                    
                    // デバッグ用: 編集モードかどうかを確認
                    if editingTemplate != nil {
                        print("編集モード: 既存テンプレートID = \(editingTemplate!.id)")
                    } else {
                        print("新規作成モード: 新しいID = \(newTemplate.id)")
                    }
                    
                    onSave(newTemplate)
                    dismiss()
                        }) {
                            Text("保存")
                                .font(.system(size: 22, weight: .bold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity, minHeight: 56)
                                .background(title.isEmpty ? Color.gray : Color(.darkGray))
                                .cornerRadius(22)
                        }
                        .disabled(title.isEmpty)
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 32)
                }
                .padding(.top, 8)
            }
        }
    }
}

struct AlternativeTaskEditView: View {
    @State private var title: String = ""
    @State private var duration: Int = 30
    @State private var memo: String = ""
    @State private var templateId: UUID? = nil
    @State private var color: String = "#007AFF"
    @State private var showWeeklyTodoSheet = false
    @State private var showTaskTemplateSheet = false
    @StateObject private var weeklyTodoManager = WeeklyTodoManager.shared
    @StateObject private var taskTemplateManager = TaskTemplateManager.shared
    @Environment(\.dismiss) var dismiss
    let alternativeTask: AlternativeTask?
    let onSave: (AlternativeTask?) -> Void
    
    init(alternativeTask: AlternativeTask?, onSave: @escaping (AlternativeTask?) -> Void) {
        self.alternativeTask = alternativeTask
        self.onSave = onSave
        _title = State(initialValue: alternativeTask?.title ?? "")
        _duration = State(initialValue: alternativeTask?.duration ?? 30)
        _memo = State(initialValue: alternativeTask?.memo ?? "")
        _templateId = State(initialValue: alternativeTask?.templateId)
        _color = State(initialValue: alternativeTask?.color ?? "#007AFF")
    }
    
    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("代替タスク情報")) {
                    // 今週のToDoから選択ボタン
                    Button(action: { showWeeklyTodoSheet = true }) {
                        HStack {
                            Image(systemName: "star.fill")
                                .foregroundColor(Color(hex: "2A0800"))
                            Text("今週のToDoから選択")
                                .foregroundColor(Color(hex: "2A0800"))
                        }
                    }
                    
                    // タスクテンプレートから選択ボタン
                    Button(action: { showTaskTemplateSheet = true }) {
                        HStack {
                            Image(systemName: "list.bullet.clipboard")
                                .foregroundColor(Color(hex: "2A0800"))
                            Text("タスクテンプレートから選択")
                                .foregroundColor(Color(hex: "2A0800"))
                        }
                    }
                    
                    TextField("タイトル", text: $title)
                    HStack {
                        Text("所要時間: ")
                        TextField("分", value: $duration, formatter: NumberFormatter())
                            .keyboardType(.numberPad)
                            .frame(width: 60)
                            .textFieldStyle(RoundedBorderTextFieldStyle())
                        Stepper("", value: $duration, in: 5...240, step: 5)
                    }
                    .padding(.vertical, 4)
                    TextField("メモ", text: $memo)
                }
            }
            .navigationTitle("代替タスク編集")
            .navigationBarItems(
                leading: Button("キャンセル") {
                    dismiss()
                },
                trailing: Button("保存") {
                    if !title.isEmpty {
                        let newTask = AlternativeTask(title: title, duration: duration, memo: memo, templateId: templateId, color: color)
                        onSave(newTask)
                    } else {
                        onSave(nil)
                    }
                    dismiss()
                }
            )
        }
        .sheet(isPresented: $showWeeklyTodoSheet) {
            WeeklyTodoSelectionView(
                todoManager: weeklyTodoManager,
                onSelect: { todo in
                    // 今週のToDoの内容を反映
                    self.title = todo.title
                    self.duration = todo.duration
                    self.memo = "今週のToDoから追加"
                    self.showWeeklyTodoSheet = false
                }
            )
        }
        .sheet(isPresented: $showTaskTemplateSheet) {
            TaskTemplateSelectionView(
                templateManager: taskTemplateManager,
                onSelect: { template in
                    // テンプレートの内容を反映
                    self.title = template.title
                    self.duration = template.duration
                    self.memo = template.memo
                    self.templateId = template.id
                    self.color = template.color
                    self.showTaskTemplateSheet = false
                },
                showAddButton: false,
                enableEdit: false
            )
        }
    }
}

struct TaskTemplateSelectionView: View {
    @ObservedObject var templateManager: TaskTemplateManager
    let onSelect: (TaskTemplate) -> Void
    var showAddButton: Bool = true
    var enableEdit: Bool = true
    @State private var isDeleteMode = false
    @State private var selectedForDelete: Set<UUID> = []
    @State private var showDeleteAlert = false
    @State private var showAddSheet = false
    @State private var showEditSheet = false
    @State private var editingTemplate: TaskTemplate?
    @Environment(\.dismiss) var dismiss
    
    var body: some View {
        ZStack {
            Color(hex: "D4E1E8")!.ignoresSafeArea()
        VStack(spacing: 0) {
                // ヘッダー
            HStack {
                    Button(action: {
                        dismiss()
                    }) {
                        Image(systemName: "chevron.left")
                            .font(.title2)
                            .foregroundColor(Color(hex: "2A0800")!)
                    }
                    
                    Text("タスクテンプレ一覧")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundColor(Color(hex: "2A0800")!)
                    
                Spacer()
                    
                    HStack(spacing: 16) {
                if isDeleteMode {
                    Button("キャンセル") {
                        isDeleteMode = false
                        selectedForDelete.removeAll()
                    }
                            .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.blue)
                } else {
                    Button(action: {
                        isDeleteMode = true
                    }) {
                        Image(systemName: "trash")
                            .font(.title2)
                            .foregroundColor(.red)
                    }
                }
                        
                        if showAddButton {
                            Button(action: { showAddSheet = true }) {
                                Image(systemName: "plus.circle.fill")
                                    .font(.title2)
                                    .foregroundColor(Color(hex: "2A0800")!)
                            }
                        }
                    }
                }
                .padding()
                .background(Color.white)
                .shadow(color: .black.opacity(0.1), radius: 2, y: 1)
                
                ScrollView {
                    VStack(spacing: 20) {
                        // タスクテンプレート機能の説明（常に表示）
                        VStack(alignment: .leading, spacing: 8) {
                            Text("ここではよく使うタスクの設定を保存することができます。")
                                .font(.system(size: 14))
                                .foregroundColor(Color(hex: "2A0800")!.opacity(0.8))
                            
                            Text("これによりタスクの達成率や適切な開始時間、所要時間を分析タブで把握できるようになります。")
                                .font(.system(size: 14))
                                .foregroundColor(Color(hex: "2A0800")!.opacity(0.8))
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 16)
                        .background(Color.white.opacity(0.8))
                        .cornerRadius(12)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 20)
                        
                        if templateManager.templates.isEmpty {
                            VStack(spacing: 16) {
                                Image(systemName: "doc.text")
                                    .font(.system(size: 48))
                                            .foregroundColor(.gray)
                                Text("タスクテンプレートがありません")
                                    .font(.system(size: 18, weight: .medium))
                                    .foregroundColor(.gray)
                                if showAddButton {
                                    Text("「+」ボタンから新しいテンプレートを作成してください")
                                        .font(.system(size: 14))
                                        .foregroundColor(.gray)
                                        .multilineTextAlignment(.center)
                                }
                            }
                            .padding(.top, 20)
                                    } else {
                            ForEach(templateManager.templates) { template in
                                TaskTemplateCard(
                                    template: template,
                                    isDeleteMode: isDeleteMode,
                                    isSelected: selectedForDelete.contains(template.id),
                                    enableEdit: enableEdit,
                                    onSelect: onSelect,
                                    onDeleteToggle: {
                                        if selectedForDelete.contains(template.id) {
                                            selectedForDelete.remove(template.id)
                                        } else {
                                            selectedForDelete.insert(template.id)
                                        }
                                    },
                                    onEdit: {
                                        editingTemplate = template
                                        showEditSheet = true
                                    }
                                )
                            }
                        }
                    }
                    .padding()
                }
                
                if isDeleteMode && !selectedForDelete.isEmpty {
                Button(action: {
                    showDeleteAlert = true
                }) {
                    Text("\(selectedForDelete.count)件削除する")
                            .font(.system(size: 18, weight: .bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding()
                            .background(Color.red)
                            .cornerRadius(16)
                    }
                .padding()
            }
            }
            }
        .navigationBarHidden(true)
		.sheet(isPresented: $showAddSheet) {
			TaskTemplateEditSheet(editingTemplate: nil, onSave: { newTemplate in
					templateManager.saveTemplate(newTemplate)
					showAddSheet = false
			}, onCancel: {
					showAddSheet = false
			})
			.presentationDetents([.medium, .large])
			.presentationDragIndicator(.visible)
		}
		.sheet(isPresented: $showEditSheet) {
            if let template = editingTemplate {
				TaskTemplateEditSheet(editingTemplate: template, onSave: { updatedTemplate in
					templateManager.updateTemplate(updatedTemplate)
					showEditSheet = false
				}, onCancel: {
					showEditSheet = false
				})
				.presentationDetents([.medium, .large])
				.presentationDragIndicator(.visible)
            }
		}
        .alert("削除確認", isPresented: $showDeleteAlert) {
            Button("キャンセル", role: .cancel) { }
            Button("削除", role: .destructive) {
                for id in selectedForDelete {
                    templateManager.deleteTemplate(id: id)
                }
                selectedForDelete.removeAll()
                isDeleteMode = false
            }
        } message: {
            Text("選択した\(selectedForDelete.count)件のテンプレートを削除しますか？")
        }
    }
}


struct AnalysisView: View {
    @Binding var allSchedules: [Date: [Schedule]]
    @Binding var goalCategories: [GoalCategory]
    @Binding var goals: [Goal]
    @StateObject private var taskTemplateManager = TaskTemplateManager.shared
    // goalCategoriesはBindingで受け取るので不要
    
    // View State
    @State private var selectedGoalCategory: GoalCategory?
    @State private var showGoalReview = false
    @State private var reviewPeriod: Goal.Period = .allTime
    @State private var selectedTemplate: TaskTemplate?
    @State private var showTemplatePicker = false
    @State private var showGoalPicker = false
    
    // Analysis Period
    @State private var selectedPeriod: AnalysisPeriod = .lastWeek
    @State private var customStartDate = Date()
    @State private var customEndDate = Date()

    var body: some View {
        ZStack {
            Color(hex: "D4E1E8")!.ignoresSafeArea()
            
            content
        }
        .sheet(isPresented: $showTemplatePicker) { templatePickerSheet }
        .sheet(isPresented: $showGoalPicker) { goalPickerSheet }
        .onChange(of: goals) { _ in
            updateGoalCategories()
        }
    }
    
    // MARK: - Body Content
    @ViewBuilder
    private var content: some View {
        if let cat = selectedGoalCategory, showGoalReview {
            GoalReviewView(
                category: cat,
                allGoals: goals,
                goals: $goals,
                allSchedules: $allSchedules,
                reviewPeriod: $reviewPeriod,
                goalCategories: goalCategories,
                onBack: {
                    showGoalReview = false
                    selectedGoalCategory = nil
                }
            )
        } else {
            analysisContent
        }
    }

    private var analysisContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // 上部に余白を追加
                Spacer().frame(height: 20)
                
                templateSelectorButton
                goalSelectorButton
                
                // 何も選択されていない時のみ説明文章を表示
                if selectedTemplate == nil && selectedGoalCategory == nil {
                    // メイン説明文章を最初に表示
                    Text("ここではタスクの実行パターンや目標達成状況を期間別に分析することであなたの習慣改善をデータでサポートします。")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(Color(hex: "2A0800")!)
                        .padding(.horizontal, 24)
                        .padding(.top, 20)
                        .padding(.bottom, 20)
                    
                    // 詳細説明文章
                    VStack(alignment: .leading, spacing: 12) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("タスク分析でできること")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(Color(hex: "2A0800")!)
                            
                            VStack(alignment: .leading, spacing: 4) {
                                Text("• 平均の開始＆所用時間、総実行回数、成功率を表示")
                                    .font(.system(size: 14))
                                    .foregroundColor(Color(hex: "2A0800")!.opacity(0.8))
                                Text("• 完了・遅延・失敗の回数を統計で確認")
                                    .font(.system(size: 14))
                                    .foregroundColor(Color(hex: "2A0800")!.opacity(0.8))
                                Text("• 時間帯別の成功率をグラフで表示")
                                    .font(.system(size: 14))
                                    .foregroundColor(Color(hex: "2A0800")!.opacity(0.8))
                            }
                        }
                        .padding(.horizontal, 24)
                        
                        VStack(alignment: .leading, spacing: 8) {
                            Text("目標分析でできること")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(Color(hex: "2A0800")!)
                            
                            VStack(alignment: .leading, spacing: 4) {
                                Text("• 目標の達成状況を期間別に分析")
                                    .font(.system(size: 14))
                                    .foregroundColor(Color(hex: "2A0800")!.opacity(0.8))
                                Text("• 気づきや改善点の記録")
                                    .font(.system(size: 14))
                                    .foregroundColor(Color(hex: "2A0800")!.opacity(0.8))
                                Text("• 前進している感覚を得られモチベUP！")
                                    .font(.system(size: 14))
                                    .foregroundColor(Color(hex: "2A0800")!.opacity(0.8))
                            }
                        }
                        .padding(.horizontal, 24)
                    }
                    .padding(.bottom, 20)
                }
                
                if let template = selectedTemplate {
                    TemplateAnalysisView(analysis: templateAnalysis(template))
                        .padding(.top, 8)
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .padding(.bottom, 24)
        }
    }

    // MARK: - Sheets
    private var templatePickerSheet: some View {
        NavigationView {
            TaskTemplateSelectionView(templateManager: taskTemplateManager, onSelect: { template in
                self.selectedTemplate = template
                showTemplatePicker = false
            }, showAddButton: false, enableEdit: false)
        }
    }

    private var goalPickerSheet: some View {
        NavigationView {
            GoalCategoryListView(
                categories: $goalCategories,
                onSelect: { category in
                    self.selectedGoalCategory = category
                    self.showGoalReview = true
                    showGoalPicker = false
                },
                onAdd: { newCategory in
                    goalCategories.append(newCategory)
                },
                showHidden: true,
                showAddButton: false
            )
        }
    }
    
    // MARK: - UI Components
    private var periodSelector: some View {
        Picker("分析期間", selection: $selectedPeriod) {
            ForEach(AnalysisPeriod.allCases, id: \.self) { period in
                Text(period.rawValue).tag(period)
            }
        }
        .pickerStyle(SegmentedPickerStyle())
        .padding(.top, 16)
        .padding(.horizontal)
    }
    
    private var customDatePickers: some View {
        HStack {
            DatePicker("開始", selection: $customStartDate, displayedComponents: .date)
            DatePicker("終了", selection: $customEndDate, displayedComponents: .date)
        }
        .padding(.horizontal)
    }
    
    private var templateSelectorButton: some View {
        Button(action: { showTemplatePicker = true }) {
            HStack {
                Text(selectedTemplate?.title ?? "タスクを分析")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(selectedTemplate == nil ? .gray : Color(hex: "2A0800")!)
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundColor(.gray)
            }
            .padding()
            .background(Color.white)
            .cornerRadius(18)
        }
        .padding(.horizontal)
    }
    
    private var goalSelectorButton: some View {
        Button(action: { showGoalPicker = true }) {
            HStack {
                Text(selectedGoalCategory?.name ?? "目標を分析")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(selectedGoalCategory == nil ? .gray : Color(hex: "2A0800")!)
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundColor(.gray)
            }
            .padding()
            .background(Color.white)
            .cornerRadius(18)
        }
        .padding(.horizontal)
    }

    // MARK: - Data Logic
    private func updateGoalCategories() {
        let uniqueCategoryNames = Set(goals.map { $0.categoryName })
        self.goalCategories = uniqueCategoryNames.map { GoalCategory(name: $0) }.sorted { $0.name < $1.name }
    }
    
    // ContentView側でロード/セーブするためここでは未使用

    private func templateAnalysis(_ template: TaskTemplate) -> TemplateAnalysis {
        let relevantSchedules = allSchedules.values.flatMap { $0 }
        let tasks = relevantSchedules.filter { $0.title == template.title && ($0.status == .completed || $0.status == .delayed || $0.status == .failed) }
        let totalCount = tasks.count
        let completedCount = tasks.filter { $0.status == .completed }.count
        let failedCount = tasks.filter { $0.status == .failed }.count
        let delayedCount = tasks.filter { $0.status == .delayed }.count

        let averageDuration = totalCount > 0 ? tasks.reduce(0) { $0 + Double($1.duration) } / Double(totalCount) : 0
        
        let averageStartHour = totalCount > 0 ? tasks.reduce(0.0) {
            let calendar = Calendar.current
            let hour = calendar.component(.hour, from: $1.time)
            let minute = calendar.component(.minute, from: $1.time)
            return $0 + Double(hour) + Double(minute) / 60.0
        } / Double(totalCount) : 0
        
        let successRate = totalCount > 0 ? Double(completedCount) / Double(totalCount) * 100 : 0
        let failRate = totalCount > 0 ? Double(failedCount) / Double(totalCount) * 100 : 0
        let delayedRate = totalCount > 0 ? Double(delayedCount) / Double(totalCount) * 100 : 0

        var hourlySuccessRates: [Int: (success: Int, total: Int)] = [:]
        for task in tasks {
            let hour = Calendar.current.component(.hour, from: task.time)
            var current = hourlySuccessRates[hour] ?? (0, 0)
            current.total += 1
            if task.status == .completed {
                current.success += 1
            }
            hourlySuccessRates[hour] = current
        }

        var durationSuccessRates: [Int: (success: Int, total: Int)] = [:]
        for task in tasks {
            let duration = task.duration
            var current = durationSuccessRates[duration] ?? (0, 0)
            current.total += 1
            if task.status == .completed {
                current.success += 1
            }
            durationSuccessRates[duration] = current
        }

        let totalPoints = tasks.reduce(0.0) { $0 + $1.pointsEarned + ($1.alternativeTask?.pointsEarned ?? 0) }

        return TemplateAnalysis(
            template: template,
            totalCount: totalCount,
            completedCount: completedCount,
            failedCount: failedCount,
            delayedCount: delayedCount,
            averageStartHour: averageStartHour,
            averageDuration: averageDuration,
            successRate: successRate,
            failRate: failRate,
            delayedRate: delayedRate,
            hourlySuccessRates: hourlySuccessRates,
            durationSuccessRates: durationSuccessRates,
            totalPoints: totalPoints
        )
    }
}

struct GoalReviewView: View {
    let category: GoalCategory
    let allGoals: [Goal]
    @Binding var goals: [Goal]
    @Binding var allSchedules: [Date: [Schedule]]
    @Binding var reviewPeriod: Goal.Period
    let goalCategories: [GoalCategory]
    let onBack: () -> Void
    @State private var customDays: Int = 10
    @State private var editingSection: String? = nil
    @State private var editingGoal: Goal? = nil
    @State private var batchEditGoals: [Goal] = []
    @State private var showBatchEditSheet: Bool = false
    @State private var commonMemo: String = ""
    @State private var showCategoryChangeSheet: Bool = false
    @State private var showRewardEditSheet = false
    @State private var goalToEditReward: Goal? = nil
    var filteredGoals: [Goal] {
        let all = goals.filter { $0.categoryName == category.name }
        let cal = Calendar.current
        switch reviewPeriod {
        case .allTime:
            return all
        case .weekly:
            return all.filter { goal in
                if let expectedEnd = cal.date(byAdding: .day, value: 7, to: cal.startOfDay(for: goal.startDate)) {
                    return cal.isDate(goal.endDate, inSameDayAs: expectedEnd)
                }
                return false
            }
        case .monthly:
            return all.filter { goal in
                if let expectedEnd = cal.date(byAdding: .month, value: 1, to: cal.startOfDay(for: goal.startDate)) {
                    return cal.isDate(goal.endDate, inSameDayAs: expectedEnd)
                }
                return false
            }
        case .quarterly:
            return all.filter { goal in
                if let expectedEnd = cal.date(byAdding: .month, value: 3, to: cal.startOfDay(for: goal.startDate)) {
                    return cal.isDate(goal.endDate, inSameDayAs: expectedEnd)
                }
                return false
            }
        case .yearly:
            return all.filter { goal in
                if let expectedEnd = cal.date(byAdding: .year, value: 1, to: cal.startOfDay(for: goal.startDate)) {
                    return cal.isDate(goal.endDate, inSameDayAs: expectedEnd)
                }
                return false
            }
        case .custom:
            return all.filter { goal in
                let start = cal.startOfDay(for: goal.startDate)
                let end = cal.startOfDay(for: goal.endDate)
                let diff = cal.dateComponents([.day], from: start, to: end).day ?? 0
                return diff == customDays
            }
        }
    }
    private func periodRange(for period: Goal.Period) -> (Date?, Date?) {
        let cal = Calendar.current
        let now = Date()
        switch period {
        case .weekly:
            let start = cal.startOfDay(for: cal.date(byAdding: .day, value: -6, to: now)!)
            let end = cal.startOfDay(for: now)
            return (start, end)
        case .monthly:
            let start = cal.startOfDay(for: cal.date(byAdding: .month, value: -1, to: now)!)
            let end = cal.startOfDay(for: now)
            return (start, end)
        case .quarterly:
            let start = cal.startOfDay(for: cal.date(byAdding: .month, value: -3, to: now)!)
            let end = cal.startOfDay(for: now)
            return (start, end)
        case .yearly:
            let start = cal.startOfDay(for: cal.date(byAdding: .year, value: -1, to: now)!)
            let end = cal.startOfDay(for: now)
            return (start, end)
        case .custom:
            return (nil, nil)
        case .allTime:
            return (nil, nil)
        }
    }
    private static let dateRangeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ja_JP")
        f.dateFormat = "yy年M月d日"
        return f
    }()

    var groupedGoals: [(key: String, value: [Goal])] {
        let formatter = Self.dateRangeFormatter
        let pairs: [(String, Goal)] = filteredGoals.map { goal in
            let key: String = "\(formatter.string(from: goal.startDate)) ~ \(formatter.string(from: goal.endDate))"
            return (key, goal)
        }
        var dict: [String: [Goal]] = [:]
        for (key, goal) in pairs {
            dict[key, default: []].append(goal)
        }
        let sortedKeys: [String] = dict.keys.sorted()
        let result: [(key: String, value: [Goal])] = sortedKeys.map { key in
            (key: key, value: dict[key] ?? [])
        }
        return result
    }

    private static let daysNumberFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .none
        return f
    }()

    @ViewBuilder
    private var reviewListView: some View {
        List {
            if groupedGoals.isEmpty {
                emptyStateView
            } else {
                goalsListView
            }
        }
        .scrollContentBackground(.hidden)
        .listStyle(PlainListStyle())
    }
    
    private var emptyStateView: some View {
        Text("該当する目標はありません")
            .foregroundColor(.gray)
    }
    
    private var goalsListView: some View {
        ForEach(groupedGoals, id: \.key) { group in
            Section(header: sectionHeader(for: group.key)) {
                ForEach(group.value, id: \.id) { goal in
                            goalRow(for: goal) { goal in
                                print("DEBUG: GoalReviewView コールバック - goal.title: \(goal.title)")
                                print("DEBUG: GoalReviewView コールバック - goal.reward: \(goal.reward?.description ?? "nil")")
                                goalToEditReward = goal
                                print("DEBUG: GoalReviewView コールバック後 - goalToEditReward: \(goalToEditReward?.title ?? "nil")")
                            }
                }
                memoSection(for: group.value)
            }
            .listRowBackground(Color.white.opacity(0.5))
        }
    }

    var body: some View {
        ZStack {
            Color(hex: "D4E1E8")!.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    Button(action: { onBack() }) {
                        Image(systemName: "chevron.left")
                            .font(.title2)
                            .padding(.leading, 8)
                            .foregroundColor(Color(hex: "2A0800")!)
                    }
                    .padding(.trailing, 8)
                    Spacer(minLength: 0)
                    Text("目標の振り返り")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundColor(Color(hex: "2A0800")!)
                        .frame(maxWidth: .infinity, alignment: .center)
                    Spacer(minLength: 40)
                }
                .padding(.top)
                Picker("期間", selection: $reviewPeriod) {
                    ForEach(Goal.Period.allCases) { period in
                            Text(period.rawValue).tag(period)
                        }
                    }
                    .pickerStyle(SegmentedPickerStyle())
                    .padding()
                // ここに日数入力欄を追加
                if reviewPeriod == .custom {
                    HStack {
                        Text("期間を指定")
                            .font(.subheadline)
                        TextField("日数", value: $customDays, formatter: NumberFormatter())
                            .keyboardType(.numberPad)
                            .frame(width: 60)
                            .textFieldStyle(RoundedBorderTextFieldStyle())
                        Text("日間")
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 4)
                }
                Spacer().frame(height: 16)
                reviewListView
            }
        }
        .sheet(isPresented: $showBatchEditSheet) {
            let targetIds = Set(batchEditGoals.map { $0.id })
            GoalsBatchEditSheet(goals: $goals, allSchedules: $allSchedules, onSave: { updatedGoals in
                // 変更されたgoalsを直接反映
                print("DEBUG: onSave呼び出し - updatedGoals count: \(updatedGoals.count)")
                print("DEBUG: 更新前のgoals count: \(goals.count)")
                goals = updatedGoals
                print("DEBUG: 更新後のgoals count: \(goals.count)")
                print("DEBUG: 更新後の最初の目標のisCompleted: \(goals.first?.isCompleted ?? false)")
                // UserDefaultsにも保存
                if let data = try? JSONEncoder().encode(goals) {
                    UserDefaults.standard.set(data, forKey: "savedGoals")
                }
                showBatchEditSheet = false
                editingSection = nil
            }, targetGoalIds: targetIds)
        }
        .fullScreenCover(item: $editingGoal) { goal in
            GoalEditSheet(goal: goal, onSave: { updatedGoal in
                if let idx = goals.firstIndex(where: { $0.id == updatedGoal.id }) {
                    goals[idx] = updatedGoal
                }
                editingGoal = nil
                saveGoalsToUserDefaults()
            }, onDelete: { goalToDelete in
                goals.removeAll { $0.id == goalToDelete.id }
                editingGoal = nil
                saveGoalsToUserDefaults()
            }, onCancel: {
                editingGoal = nil
            }, allSchedules: allSchedules, goalCategories: goalCategories, isSimple: true)
        }
        .onChange(of: goals) { _ in
            // goalsが変更された時に確実に再計算
            // 強制的にViewを更新
        }
        .onChange(of: showBatchEditSheet) { show in
            if show {
                print("DEBUG: showBatchEditSheet = true - batchEditGoals count: \(batchEditGoals.count)")
                let targetIds = Set(batchEditGoals.map { $0.id })
                print("DEBUG: showBatchEditSheet = true - targetIds count: \(targetIds.count)")
                print("DEBUG: showBatchEditSheet = true - targetIds: \(targetIds)")
            }
        }
        .sheet(isPresented: $showCategoryChangeSheet) {
            if let goalBeingEdited = editingGoal {
                CategoryChangeSheet(goal: goalBeingEdited, goalCategories: goalCategories, onSave: { newCategoryName in
                    if let idx = goals.firstIndex(where: { $0.id == goalBeingEdited.id }) {
                        var updatedGoal = goals[idx]
                        updatedGoal.categoryName = newCategoryName
                        goals[idx] = updatedGoal
                    }
                    showCategoryChangeSheet = false
                    self.editingGoal = nil
                    saveGoalsToUserDefaults()
                }, onCancel: {
                    showCategoryChangeSheet = false
                    self.editingGoal = nil
                })
            }
        }
        .sheet(item: $goalToEditReward) { goal in
            RewardEditSheet(
                goal: goal,
                onSave: { updatedGoal in
                    if let idx = goals.firstIndex(where: { $0.id == goal.id }) {
                        goals[idx] = updatedGoal
                    }
                    goalToEditReward = nil
                },
                onCancel: {
                    goalToEditReward = nil
                }
            )
        }
    }
    private func saveGoalsToUserDefaults() {
        if let data = try? JSONEncoder().encode(goals) {
            UserDefaults.standard.set(data, forKey: "savedGoals")
        }
    }
    private func shortDateString(date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ja_JP")
        formatter.dateFormat = "yy年M月d日"
        return formatter.string(from: date)
    }
    
    @ViewBuilder
    private func sectionHeader(for key: String) -> some View {
        HStack {
            Text(key)
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(Color(hex: "2A0800")!)
            Spacer()
            Button(action: {
                if editingSection == key {
                    editingSection = nil
                } else {
                    editingSection = key
                    if let group = groupedGoals.first(where: { $0.key == key }) {
                        // group.valueを直接使用
                        batchEditGoals = group.value
                        print("DEBUG: batchEditGoals設定 - count: \(batchEditGoals.count)")
                        for goal in batchEditGoals {
                            print("DEBUG: batchEditGoals設定 - goal ID: \(goal.id), isCompleted: \(goal.isCompleted)")
                        }
                        showBatchEditSheet = true
                    }
                }
            }) {
                Image(systemName: "pencil")
                    .font(.subheadline)
                    .foregroundColor(Color(hex: "2A0800")!)
            }
        }
    }
    
    @ViewBuilder
    private func goalRow(for goal: Goal, onRewardTap: @escaping (Goal) -> Void) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(goal.title)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(Color(hex: "2A0800")!)
                
                Text("期限: \(shortDateString(date: goal.endDate))")
                    .font(.caption)
                    .foregroundColor(.gray)
                
                // ご褒美とポイント目標の表示
                if let reward = goal.reward {
                    VStack(alignment: .leading, spacing: 2) {
                        // ご褒美の説明
                        HStack {
                            Image(systemName: "gift.fill")
                                .font(.caption)
                                .foregroundColor(.orange)
                            Text(reward.description)
                                .font(.caption)
                                .foregroundColor(Color(hex: "2A0800")!)
                        }
                        .onTapGesture {
                            print("DEBUG: GoalReviewView ご褒美タップ - goal.title: \(goal.title)")
                            print("DEBUG: GoalReviewView ご褒美タップ - goal.reward: \(goal.reward?.description ?? "nil")")
                            onRewardTap(goal)
                        }
                        
                        // ポイント目標とタスクテンプレート
                        if !reward.taskTemplates.isEmpty {
                            let totalPoints = reward.taskTemplates.reduce(0) { $0 + $1.pointsToEarn }
                            let currentPointsRaw = calculateCurrentPoints(for: goal, templates: reward.taskTemplates)
                            let currentPoints = Double(currentPointsRaw) / 2.0  // 内部値を0.5で割って表示
                            
                            HStack {
                                Text("\(String(format: "%.1f", currentPoints))/\(totalPoints)ポイント")
                                    .font(.caption)
                                    .foregroundColor(Color(hex: "2A0800")!)
                            }
                            
                            // タスクテンプレート名の表示
                            VStack(alignment: .leading, spacing: 1) {
                                ForEach(reward.taskTemplates, id: \.id) { template in
                                    let templateCurrentPointsRaw = calculateTemplatePoints(for: goal, template: template)
                                    let templateCurrentPoints = Double(templateCurrentPointsRaw) / 2.0  // 内部値を0.5で割って表示
                                    HStack {
                                        Text("• \(template.templateTitle)")
                                            .font(.caption2)
                                            .foregroundColor(Color(hex: "2A0800")!.opacity(0.8))
                                        Spacer()
                                        Text("\(String(format: "%.1f", templateCurrentPoints))/\(template.pointsToEarn)")
                                            .font(.caption2)
                                            .foregroundColor(Color(hex: "2A0800")!.opacity(0.8))
                                    }
                                }
                            }
                            .padding(.top, 1)
                        }
                    }
                    .padding(.top, 2)
                }
            }
            Spacer()
            Text(goal.isCompleted ? "達成" : "未達成")
                .foregroundColor(goal.isCompleted ? .green : .red)
        }
    }
    
    @ViewBuilder
    private func memoSection(for goals: [Goal]) -> some View {
        let memos = Set(goals.map { $0.memo })
        if !memos.isEmpty && !(memos.count == 1 && memos.first == "") {
            VStack(alignment: .leading, spacing: 4) {
                Divider()
                Text("メモ")
                    .font(.caption)
                    .foregroundColor(.gray)
                if memos.count == 1 {
                    Text(memos.first ?? "")
                        .font(.body)
                        .foregroundColor(Color(hex: "2A0800")!)
                } else {
                    Text("（複数のメモあり）")
                        .font(.body)
                        .foregroundColor(.secondary)
                }
            }
            .padding(.top, 4)
        }
    }
    
    // 目標の現在のポイントを計算
    private func calculateCurrentPoints(for goal: Goal, templates: [RewardTaskTemplate]) -> Int {
        let calendar = Calendar.current
        let startDate = calendar.startOfDay(for: goal.startDate)
        let endDate = calendar.startOfDay(for: goal.endDate)
        
        var totalPoints = 0
        
        for template in templates {
            totalPoints += calculateTemplatePoints(for: goal, template: template)
        }
        
        return totalPoints
    }
    
    // 特定のテンプレートの現在のポイントを計算
    private func calculateTemplatePoints(for goal: Goal, template: RewardTaskTemplate) -> Int {
        let calendar = Calendar.current
        let startDate = calendar.startOfDay(for: goal.startDate)
        let endDate = calendar.startOfDay(for: goal.endDate)
        
        var points = 0
        
        // 目標期間内のスケジュールを検索
        for (date, schedules) in allSchedules {
            if date >= startDate && date <= endDate {
                for schedule in schedules {
                    // テンプレートのタイトルと一致するスケジュールを探す
                    if schedule.title == template.templateTitle {
                        // スケジュールのステータスに基づいてポイントを計算
                        // 1回のスケジュール完了で1ポイント、遅延で0.5ポイント
                        switch schedule.status {
                        case .completed:
                            points += 2  // 完了: 2ポイント（表示時に1.0ポイント）
                        case .delayed:
                            points += 1  // 遅延: 1ポイント（表示時に0.5ポイント）
                        case .failed, .notStarted, .none:
                            break
                        }
                    }
                }
            }
        }
        
        return points
    }
}

struct TemplateAnalysisView: View {
    let analysis: TemplateAnalysis
    
    var body: some View {
        VStack(spacing: 20) {
            VStack(alignment: .leading, spacing: 10) {
                Text(analysis.template.title)
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(Color(hex: "2A0800")!)
            // ↓ここから色背景を追加
            }
            .padding()
            .background(
                Group {
                    let colorString = analysis.template.color
                    let isGradient = colorString.contains("-")
                    if isGradient {
                        let hexes = colorString.split(separator: "-").map { String($0) }
                        let colors = hexes.compactMap { Color(hex: $0) }
                        if colors.count == 2 {
                            LinearGradient(
                                gradient: Gradient(colors: colors),
                                startPoint: .leading,
                                endPoint: .trailing
                            ).opacity(0.3)
                        } else {
                            Color.blue.opacity(0.3)
                        }
                    } else if !colorString.isEmpty, let c = Color(hex: colorString) {
                        c.opacity(0.3)
                    } else {
                        Color.blue.opacity(0.3)
                    }
                }
            )
            .cornerRadius(18)
                
                HStack {
                    VStack(alignment: .leading) {
                        Text("平均所要時間")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(Color(hex: "2A0800")!.opacity(0.7))
                        Text(String(format: "%.1f分", analysis.averageDuration))
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(Color(hex: "2A0800")!)
                    }
                    Spacer()
                    VStack(alignment: .trailing) {
                        Text("平均開始時間")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(Color(hex: "2A0800")!.opacity(0.7))
                        Text(String(format: "%.1f時", analysis.averageStartHour))
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(Color(hex: "2A0800")!)
                }
            }
            .padding()
            .background(Color.white)
            .cornerRadius(18)

            VStack(alignment: .leading, spacing: 10) {
                Text("実行状況")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(Color(hex: "2A0800")!)
                
                HStack {
                    StatBox(title: "総実行回数", value: "\(analysis.totalCount)回")
                    StatBox(title: "成功率", value: String(format: "%.1f%%", analysis.successRate))
                }
                
                HStack {
                    StatBox(title: "完了", value: "\(analysis.completedCount)回", color: .green)
                    StatBox(title: "遅延", value: "\(analysis.delayedCount)回", color: .orange)
                    StatBox(title: "失敗", value: "\(analysis.failedCount)回", color: .red)
                }
            }
            .padding()
            .background(Color.white)
            .cornerRadius(18)

            if !analysis.hourlySuccessRates.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("時間帯別成功率")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(Color(hex: "2A0800")!)
                    
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 15) {
                            ForEach(Array(analysis.hourlySuccessRates.keys.sorted()), id: \.self) { hour in
                                if let data = analysis.hourlySuccessRates[hour] {
                                    VStack {
                                        Text("\(hour)時")
                                            .font(.system(size: 14, weight: .bold))
                                            .foregroundColor(Color(hex: "2A0800")!.opacity(0.7))
                                        Text(String(format: "%.0f%%", Double(data.success) / Double(data.total) * 100))
                                            .font(.system(size: 18, weight: .bold))
                                            .foregroundColor(Color(hex: "2A0800")!)
                                        Text("(\(data.success)/\(data.total))")
                                            .font(.caption2)
                                            .foregroundColor(.gray)
                                    }
                                    .frame(width: 60)
                                    .padding(.vertical, 8)
                                    .background(Color.white.opacity(0.5))
                                    .cornerRadius(12)
                                }
                            }
                        }
                        .padding(.horizontal)
                    }
                }
                .padding()
                .background(Color.white)
                .cornerRadius(18)
            }

            if !analysis.durationSuccessRates.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("所要時間別成功率")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(Color(hex: "2A0800")!)
                    
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 15) {
                            ForEach(Array(analysis.durationSuccessRates.keys.sorted()), id: \.self) { duration in
                                if let data = analysis.durationSuccessRates[duration] {
                                    VStack {
                                        Text("\(duration)分")
                                            .font(.system(size: 14, weight: .bold))
                                            .foregroundColor(Color(hex: "2A0800")!.opacity(0.7))
                                        Text(String(format: "%.0f%%", Double(data.success) / Double(data.total) * 100))
                                            .font(.system(size: 18, weight: .bold))
                                            .foregroundColor(Color(hex: "2A0800")!)
                                        Text("(\(data.success)/\(data.total))")
                                            .font(.caption2)
                                            .foregroundColor(.gray)
                                    }
                                    .frame(width: 60)
                                    .padding(.vertical, 8)
                                    .background(Color.white.opacity(0.5))
                                    .cornerRadius(12)
                                }
                            }
                        }
                        .padding(.horizontal)
                    }
                }
                .padding()
                .background(Color.white)
                .cornerRadius(18)
            }
        }
        .padding()
        .padding(.bottom, 60)
    }
}

struct StatBox: View {
    let title: String
    let value: String
    var color: Color? = nil
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(Color(hex: "2A0800")!.opacity(0.7))
            Text(value)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(color ?? Color(hex: "2A0800")!)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color.white.opacity(0.5))
        .cornerRadius(12)
    }
}

// ルーティン管理用マネージャー
class RoutineTemplateManager: ObservableObject {
    static let shared = RoutineTemplateManager()
    @Published var routines: [RoutineTemplate] = []
    private let routinesKey = "savedRoutineTemplates"
    private init() {
        loadRoutines()
    }
    func loadRoutines() {
        if let data = UserDefaults.standard.data(forKey: routinesKey) {
            if let decoded = try? JSONDecoder().decode([RoutineTemplate].self, from: data) {
                routines = decoded
            }
        }
    }
    func saveRoutines() {
        if let data = try? JSONEncoder().encode(routines) {
            UserDefaults.standard.set(data, forKey: routinesKey)
        }
    }
    func addRoutine(_ routine: RoutineTemplate) {
        routines.append(routine)
        saveRoutines()
    }
    func deleteRoutine(_ routine: RoutineTemplate) {
        routines.removeAll { $0.id == routine.id }
        saveRoutines()
    }
    
    func deleteRoutine(withId id: UUID) {
        routines.removeAll { $0.id == id }
        saveRoutines()
    }
    func updateRoutine(_ routine: RoutineTemplate) {
        if let idx = routines.firstIndex(where: { $0.id == routine.id }) {
            routines[idx] = routine
            saveRoutines()
        }
    }
}

// タスクテンプレートカード
struct TaskTemplateCard: View {
    let template: TaskTemplate
    let isDeleteMode: Bool
    let isSelected: Bool
    let enableEdit: Bool
    let onSelect: (TaskTemplate) -> Void
    let onDeleteToggle: () -> Void
    let onEdit: () -> Void
    
    var body: some View {
        HStack {
            if isDeleteMode {
                Button(action: onDeleteToggle) {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .foregroundColor(isSelected ? .red : .gray)
                        .font(.title2)
                }
            }
            
            Button(action: {
                if !isDeleteMode {
                    if enableEdit {
                        onEdit()
                    } else {
                        onSelect(template)
                    }
                }
            }) {
                HStack {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(template.title)
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(Color(hex: "2A0800")!)
                            .multilineTextAlignment(.leading)
                        
                        if !template.memo.isEmpty {
                            Text(template.memo)
                                .font(.system(size: 14))
                                .foregroundColor(.gray)
                                .multilineTextAlignment(.leading)
                        }
                        
                        HStack {
                            // 開始時間（デフォルトは9:00）
                            let defaultStartTime = getDefaultStartTime(for: template)
                            Text(formatTime(defaultStartTime))
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.gray)
                            
                            Text("〜")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.gray)
                            
                            // 終了時間
                            Text(formatTime(calculateEndTime(startTime: defaultStartTime, duration: template.duration)))
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.gray)
                            
                            Text("（\(template.duration)分）")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.gray)
                            
                            Spacer()
                            
                            if enableEdit {
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 14))
                                    .foregroundColor(.gray)
                            }
                        }
                    }
                    
                    Spacer()
                }
                .padding()
                .background(
                    Group {
                        let colorString = template.color
                        let isGradient = colorString.contains("-")
                        if isGradient {
                            let hexes = colorString.split(separator: "-").map { String($0) }
                            let colors = hexes.compactMap { Color(hex: $0) }
                            if colors.count == 2 {
                                LinearGradient(
                                    gradient: Gradient(colors: colors),
                                    startPoint: .leading,
                                    endPoint: .trailing
                                ).opacity(0.6)
                            } else {
                                Color.blue.opacity(0.6)
                            }
                        } else if !colorString.isEmpty, let c = Color(hex: colorString) {
                            c.opacity(0.6)
                        } else {
                            Color.blue.opacity(0.6)
                        }
                    }
                )
                .cornerRadius(18)
                .shadow(color: Color.black.opacity(0.08), radius: 4, x: 0, y: 2)
            }
            .buttonStyle(PlainButtonStyle())
            .disabled(isDeleteMode)
        }
        .padding(.horizontal)
    }
    
    // 時間をフォーマットする関数
    private func formatTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }
    
    // 終了時間を計算する関数
    private func calculateEndTime(startTime: Date, duration: Int) -> Date {
        return Calendar.current.date(byAdding: .minute, value: duration, to: startTime) ?? startTime
    }
    
    // デフォルトの開始時間を取得する関数
    private func getDefaultStartTime(for template: TaskTemplate) -> Date {
        // startTimeが今日の日付でない場合（古いデータの場合）、デフォルト時間を設定
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let templateDay = calendar.startOfDay(for: template.startTime)
        
        if templateDay != today {
            // 古いデータの場合は、デフォルトで9:00を設定
            return calendar.date(bySettingHour: 9, minute: 0, second: 0, of: Date()) ?? Date()
        } else {
            // 今日のデータの場合は、そのまま使用
            return template.startTime
        }
    }
}

struct TemplateListView: View {
    @Binding var allSchedules: [Date: [Schedule]]
    @Binding var templates: [TaskTemplate]
    @State private var selectedTemplate: TaskTemplate? = nil // タスクテンプレート用
    @State private var selectedRoutine: RoutineTemplate? = nil // ルーティン用
    @State private var showDeleteAlert = false
    @State private var routinesToDelete: Set<UUID> = []
    @State private var isDeleteMode = false
    @State private var showCalendarSheet = false
    @State private var selectedDates: Set<Date> = []
    @ObservedObject private var routineManager = RoutineTemplateManager.shared
    @Environment(\.dismiss) var dismiss
    var body: some View {
        ZStack {
            Color(hex: "D4E1E8")!.ignoresSafeArea()
            VStack(spacing: 0) {
                // ヘッダー
                HStack {
                    Button(action: {
                        dismiss()
                    }) {
                        Image(systemName: "chevron.left")
                            .font(.title2)
                            .foregroundColor(Color(hex: "2A0800")!)
                    }
                    
                    Text("ルーティン一覧")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundColor(Color(hex: "2A0800")!)
                    
                    Spacer()
                    
                    if isDeleteMode {
                        Button(action: {
                            isDeleteMode = false
                            routinesToDelete.removeAll()
                        }) {
                            Text("キャンセル")
                                .foregroundColor(.gray)
                                .fontWeight(.medium)
                        }
                        
                        Button(action: {
                            if !routinesToDelete.isEmpty {
                                showDeleteAlert = true
                            }
                        }) {
                            Text("削除")
                                .foregroundColor(.red)
                                .fontWeight(.medium)
                        }
                        .disabled(routinesToDelete.isEmpty)
                    } else {
                        Button(action: {
                            isDeleteMode = true
                        }) {
                            Image(systemName: "trash")
                                .foregroundColor(.red)
                                .font(.title2)
                        }
                    }
                }
                .padding()
                .background(Color.white)
                .shadow(color: .black.opacity(0.1), radius: 2, y: 1)
                
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(spacing: 16) {
                        ForEach(routineManager.routines) { routine in
                            Button(action: {
                                if isDeleteMode {
                                    if routinesToDelete.contains(routine.id) {
                                        routinesToDelete.remove(routine.id)
                                    } else {
                                        routinesToDelete.insert(routine.id)
                                    }
                                } else {
                                    selectedRoutine = routine
                                    showCalendarSheet = true
                                }
                            }) {
                                HStack {
                                    if isDeleteMode {
                                        Image(systemName: routinesToDelete.contains(routine.id) ? "checkmark.circle.fill" : "circle")
                                            .foregroundColor(routinesToDelete.contains(routine.id) ? .green : .gray)
                                            .font(.title2)
                                    }
                                    
                                    Text(routine.title)
                                        .font(.system(size: 20, weight: .bold))
                                        .foregroundColor(Color(hex: "2A0800")!)
                                    
                                    Spacer()
                                    
                                    if !isDeleteMode {
                                        Image(systemName: "chevron.right")
                                            .foregroundColor(Color(hex: "2A0800")!)
                                    }
                                }
                                .padding()
                                .background(Color.white)
                                .cornerRadius(18)
                                .shadow(color: Color.black.opacity(0.08), radius: 4, x: 0, y: 2)
                            }
                            .padding(.horizontal)
                        }
                    }
                    .padding(.top, 8)
                }
            }
        }
        .navigationBarHidden(true)
        .alert("ルーティンを削除", isPresented: $showDeleteAlert) {
            Button("削除", role: .destructive) {
                for routineId in routinesToDelete {
                    routineManager.deleteRoutine(withId: routineId)
                }
                routinesToDelete.removeAll()
                isDeleteMode = false
            }
            Button("キャンセル", role: .cancel) {}
        } message: {
            Text("選択された\(routinesToDelete.count)個のルーティンを削除しますか？この操作は取り消せません。")
        }
        .sheet(isPresented: $showCalendarSheet) {
                if let routine = selectedRoutine {
                    CalendarSelectionView(
                        routine: routine,
                        selectedDates: $selectedDates,
                        onApply: { dates in
                            applyRoutineToDates(routine, dates: dates)
                            showCalendarSheet = false
                            selectedDates.removeAll()
                        },
                        onCancel: {
                            showCalendarSheet = false
                            selectedDates.removeAll()
                        }
                    )
                }
            }
        }
    }
    
    private func applyRoutineToDates(_ routine: RoutineTemplate, dates: Set<Date>) {
        let calendar = Calendar.current
        for task in routine.tasks {
            for date in dates {
                let dateComponents = calendar.dateComponents([.year, .month, .day], from: date)
                var finalComponents = dateComponents
                let taskTime = calendar.dateComponents([.hour, .minute], from: task.startTime)
                finalComponents.hour = taskTime.hour
                finalComponents.minute = taskTime.minute
                if let newTime = calendar.date(from: finalComponents) {
                    let newSchedule = Schedule(
                        title: task.title,
                        time: newTime,
                        duration: task.duration,
                        memo: task.memo,
                        color: task.color
                    )
                    let dateKey = calendar.startOfDay(for: newTime)
                    if allSchedules[dateKey] != nil {
                        allSchedules[dateKey]!.append(newSchedule)
                    } else {
                        allSchedules[dateKey] = [newSchedule]
                    }
                    NotificationManager.shared.scheduleTaskNotification(schedule: newSchedule)
                }
            }
        }
    }
}

// 予定コピー用カレンダー選択画面
struct ScheduleCopySheet: View {
    let schedules: [Schedule]
    @Binding var selectedDates: Set<Date>
    let onApply: (Set<Date>) -> Void
    let onCancel: () -> Void
    @State private var currentMonth = Date()
    
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 20) {
                    Text("コピー先の日付を選択")
                        .font(.title2)
                        .bold()
                        .padding(.top, 32)
                    
                    Spacer().frame(height: 8)
                    
                    // コピー元の予定一覧を表示
                    VStack(alignment: .leading, spacing: 12) {
                        Text("コピー元の予定（\(schedules.count)件）")
                            .font(.headline)
                            .foregroundColor(Color(hex: "2A0800")!)
                        
                        ForEach(schedules) { schedule in
                            HStack {
                                Circle()
                                    .fill(Color(hex: schedule.color) ?? .blue)
                                    .frame(width: 12, height: 12)
                                
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(schedule.title)
                                        .font(.system(size: 16))
                                        .foregroundColor(Color(hex: "2A0800")!)
                                    
                                    HStack(spacing: 8) {
                                        Text(timeString(from: schedule.time))
                                            .font(.caption)
                                            .foregroundColor(.blue)
                                            .fontWeight(.medium)
                                        
                                        Text("\(schedule.duration)分")
                                            .font(.caption)
                                            .foregroundColor(.gray)
                                    }
                                }
                                
                                Spacer()
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(Color.white.opacity(0.8))
                            .cornerRadius(8)
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 16)
                    .background(Color(hex: "D4E1E8")!.opacity(0.5))
                    .cornerRadius(16)
                    .padding(.horizontal, 24)
                    
                    // カレンダー表示
                    CalendarGridView(
                        currentMonth: $currentMonth,
                        selectedDates: $selectedDates
                    )
                    
                    HStack(spacing: 16) {
                        Button("キャンセル") {
                            onCancel()
                        }
                        .foregroundColor(.gray)
                        
                        Button("コピー (\(selectedDates.count)日)") {
                            onApply(selectedDates)
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(selectedDates.isEmpty ? Color.gray : Color.blue)
                        .cornerRadius(8)
                        .disabled(selectedDates.isEmpty)
                    }
                    .padding(.bottom, 20)
                }
            }
            .navigationTitle("予定をコピー")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("キャンセル") {
                        onCancel()
                    }
                }
            }
        }
    }
    
    private func timeString(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }
}

// カレンダー選択画面
struct CalendarSelectionView: View {
    let routine: RoutineTemplate // ←外部から渡す
    @Binding var selectedDates: Set<Date>
    let onApply: (Set<Date>) -> Void
    let onCancel: () -> Void
    @State private var currentMonth = Date()
    var body: some View {
        NavigationView {
            ScrollView {
            VStack(spacing: 20) {
                Text(routine.title)
                    .font(.title2)
                    .bold()
                    .padding(.top, 32)
                Spacer().frame(height: 8)
                RoutinePieChartView(routine: routine)
                    .frame(width: 220, height: 220)
                    .padding(.top, 12)
                    .padding(.bottom, 48)
                // カレンダー表示
                CalendarGridView(
                    currentMonth: $currentMonth,
                    selectedDates: $selectedDates
                )
                
                // 選択された日付の表示
                // if !selectedDates.isEmpty {
                //     VStack(alignment: .leading, spacing: 8) {
                //         Text("選択された日付:")
                //             .font(.headline)
                //         ScrollView(.horizontal, showsIndicators: false) {
                //             HStack(spacing: 8) {
                //                 ForEach(Array(selectedDates).sorted(), id: \ .self) { date in
                //                     Text(dateString(from: date))
                //                         .padding(.horizontal, 12)
                //                         .padding(.vertical, 6)
                //                         .background(Color.blue.opacity(0.2))
                //                         .cornerRadius(8)
                //                 }
                //             }
                //             .padding(.horizontal)
                //         }
                //     }
                // }
                
                HStack(spacing: 16) {
                    Button("キャンセル") {
                        onCancel()
                    }
                    .foregroundColor(.gray)
                    
                    Button("適用 (\(selectedDates.count)日)") {
                        onApply(selectedDates)
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(selectedDates.isEmpty ? Color.gray : Color.blue)
                    .cornerRadius(8)
                    .disabled(selectedDates.isEmpty)
                }
                    .padding(.bottom, 20) // 下部に余白を追加
            }
            .padding()
            }
            .navigationBarItems(trailing: Button("閉じる") {
                onCancel()
            })
        }
    }
    
    private func dateString(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ja_JP")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}

// カレンダーグリッド
struct CalendarGridView: View {
    @Binding var currentMonth: Date
    @Binding var selectedDates: Set<Date>
    
    var body: some View {
        VStack(spacing: 16) {
            // 月の切り替え
            HStack {
                Button(action: { previousMonth() }) {
                    Image(systemName: "chevron.left")
                }
                
                Spacer()
                
                Text(monthString(from: currentMonth))
                    .font(.title2)
                    .bold()
                
                Spacer()
                
                Button(action: { nextMonth() }) {
                    Image(systemName: "chevron.right")
                }
            }
            .padding(.horizontal)
            
            // 曜日ヘッダー
            HStack {
                ForEach(["日", "月", "火", "水", "木", "金", "土"], id: \.self) { day in
                    Text(day)
                        .frame(maxWidth: .infinity)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            
            // カレンダーグリッド
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 8) {
                ForEach(daysInMonth(), id: \.self) { date in
                    if let date = date {
                        let dayDate = Calendar.current.startOfDay(for: date)
                        Button(action: {
                            toggleDate(dayDate)
                        }) {
                            Text("\(Calendar.current.component(.day, from: date))")
                                .frame(width: 32, height: 32)
                                .background(selectedDates.contains(dayDate) ? Color.blue : Color.clear)
                                .foregroundColor(selectedDates.contains(dayDate) ? .white : .primary)
                                .cornerRadius(16)
                        }
                        .disabled(isPastDate(dayDate))
                    } else {
                        Text("")
                            .frame(width: 32, height: 32)
                    }
                }
            }
        }
    }
    
    private func monthString(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ja_JP")
        formatter.dateFormat = "yyyy年M月"
        return formatter.string(from: date)
    }
    
    private func previousMonth() {
        currentMonth = Calendar.current.date(byAdding: .month, value: -1, to: currentMonth) ?? currentMonth
    }
    
    private func nextMonth() {
        currentMonth = Calendar.current.date(byAdding: .month, value: 1, to: currentMonth) ?? currentMonth
    }
    
    private func daysInMonth() -> [Date?] {
        let calendar = Calendar.current
        let startOfMonth = calendar.dateInterval(of: .month, for: currentMonth)?.start ?? currentMonth
        let firstWeekday = calendar.component(.weekday, from: startOfMonth)
        let daysInMonth = calendar.range(of: .day, in: .month, for: currentMonth)?.count ?? 0
        
        var days: [Date?] = []
        
        // 前月の日付を追加
        for _ in 1..<firstWeekday {
            days.append(nil)
        }
        
        // 今月の日付を追加
        for day in 1...daysInMonth {
            if let date = calendar.date(byAdding: .day, value: day - 1, to: startOfMonth) {
                days.append(date)
            }
        }
        
        return days
    }
    
    private func toggleDate(_ date: Date) {
        let dayDate = Calendar.current.startOfDay(for: date)
        if selectedDates.contains(dayDate) {
            selectedDates.remove(dayDate)
        } else {
            selectedDates.insert(dayDate)
        }
        print("[toggleDate] selectedDates: \(selectedDates.map { dateString(from: $0) })")
    }
    
    private func isPastDate(_ date: Date) -> Bool {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let targetDate = calendar.startOfDay(for: date)
        return targetDate < today
    }
    
    private func dateString(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ja_JP")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}

struct GoalCategoryListView: View {
    @Binding var categories: [GoalCategory]
    var onSelect: (GoalCategory) -> Void
    var onAdd: (GoalCategory) -> Void
    var showHidden: Bool = false
    var showAddButton: Bool = true
    @State private var showAddSheet = false
    @State private var newName = ""
    @State private var showDeleteAlert = false
    @State private var categoryToDelete: GoalCategory? = nil
    var body: some View {
        ZStack {
            Color(hex: "D4E1E8")!.ignoresSafeArea()
            VStack {
                Text("目標のカテゴリー")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundColor(Color(hex: "2A0800")!)
                    .padding(.top)
                if categories.isEmpty {
                    Spacer()
                    Text("カテゴリーがありません")
                        .foregroundColor(.gray)
                    Spacer()
                } else {
                    List {
                        ForEach(showHidden ? categories : categories.filter { !$0.isHidden }) { cat in
                            Button(action: { onSelect(cat) }) {
                                HStack {
                                    Text(cat.name)
                                        .font(.system(size: 18, weight: .bold))
                                        .foregroundColor(Color(hex: "2A0800")!)
                                    if cat.isHidden {
                                        Text("(非表示)")
                                            .font(.caption)
                                            .foregroundColor(.gray)
                                    }
                                    Spacer()
                                }
                                .padding(.vertical, 8)
                            }
                        }
                        .onDelete { indexSet in
                            if let index = indexSet.first {
                                let categoryToDelete = showHidden ? categories[index] : categories.filter { !$0.isHidden }[index]
                                self.categoryToDelete = categoryToDelete
                                showDeleteAlert = true
                            }
                        }
                        .listRowBackground(Color.white.opacity(0.5))
                    }
                    .scrollContentBackground(.hidden)
                    .listStyle(PlainListStyle())
                }
            }
            if showAddButton {
            Spacer()
            Button(action: { showAddSheet = true }) {
                HStack {
                    Image(systemName: "plus.circle.fill").font(.title)
                    Text("カテゴリーを追加")
                        .font(.system(size: 18, weight: .bold))
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding()
                .background(Color(hex: "2A0800")!)
                .cornerRadius(12)
                .padding([.horizontal, .bottom])
                }
            }
        }
        .sheet(isPresented: $showAddSheet) {
            NavigationView {
                Form {
                    Section(header: Text("カテゴリー名")) {
                        TextField("カテゴリー名", text: $newName)
                    }
                }
                .navigationTitle("カテゴリー追加")
                .navigationBarItems(
                    leading: Button("キャンセル") { showAddSheet = false },
                    trailing: Button("追加") {
                        let newCat = GoalCategory(name: newName)
                        onAdd(newCat)
                        newName = ""
                        showAddSheet = false
                    }.disabled(newName.isEmpty)
                )
            }
        }
        .alert("カテゴリーを削除", isPresented: $showDeleteAlert) {
            Button("キャンセル", role: .cancel) { }
            Button("削除", role: .destructive) {
                if let categoryToDelete = categoryToDelete {
                    categories.removeAll { $0.id == categoryToDelete.id }
                    self.categoryToDelete = nil
                }
            }
        } message: {
            if let categoryToDelete = categoryToDelete {
                Text("「\(categoryToDelete.name)」カテゴリーを削除します。\n\nこの操作は取り消せません。")
            }
        }
    }
}

struct GoalTabView: View {
    @Binding var goals: [Goal]
    let category: GoalCategory
    @Binding var goalCategories: [GoalCategory]
    @Binding var allSchedules: [Date: [Schedule]]
    var onBack: () -> Void
    @State private var selectedPeriod: Goal.Period = .allTime
    @State private var customDays: Int = 10
    @State private var showAddSheet = false
    // インライン編集用
    @State private var inlineEditingGoalId: UUID? = nil
    @State private var inlineEditingTitle: String = ""
    @FocusState private var isInlineTitleFocused: Bool
    @State private var showDeleteAlert = false
    @State private var showCategoryChangeSheet = false
    @State private var goalToChangeCategory: Goal? = nil
    @State private var showRewardEditSheet = false
    @State private var goalToEditReward: Goal? = nil

    private var filteredGoals: [Goal] {
        let all = goals.filter { $0.categoryName == category.name && !$0.isHidden }
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let futureGoals = all.filter { $0.endDate >= today }
        switch selectedPeriod {
        case .allTime:
            return futureGoals
        case .weekly:
            return futureGoals.filter { goal in
                if let expectedEnd = cal.date(byAdding: .day, value: 7, to: cal.startOfDay(for: goal.startDate)) {
                    return cal.isDate(goal.endDate, inSameDayAs: expectedEnd)
                }
                return false
            }
        case .monthly:
            return futureGoals.filter { goal in
                if let expectedEnd = cal.date(byAdding: .month, value: 1, to: cal.startOfDay(for: goal.startDate)) {
                    return cal.isDate(goal.endDate, inSameDayAs: expectedEnd)
                }
                return false
            }
        case .quarterly:
            return futureGoals.filter { goal in
                if let expectedEnd = cal.date(byAdding: .month, value: 3, to: cal.startOfDay(for: goal.startDate)) {
                    return cal.isDate(goal.endDate, inSameDayAs: expectedEnd)
                }
                return false
            }
        case .yearly:
            return futureGoals.filter { goal in
                if let expectedEnd = cal.date(byAdding: .year, value: 1, to: cal.startOfDay(for: goal.startDate)) {
                    return cal.isDate(goal.endDate, inSameDayAs: expectedEnd)
                }
                return false
            }
        case .custom:
            return futureGoals.filter { goal in
                let start = cal.startOfDay(for: goal.startDate)
                let end = cal.startOfDay(for: goal.endDate)
                let diff = cal.dateComponents([.day], from: start, to: end).day ?? 0
                return diff == customDays
            }
        }
    }
    private func periodRange(for period: Goal.Period) -> (Date?, Date?) {
        let cal = Calendar.current
        let now = Date()
        switch period {
        case .weekly:
            let start = cal.startOfDay(for: cal.date(byAdding: .day, value: -6, to: now)!)
            let end = cal.startOfDay(for: now)
            return (start, end)
        case .monthly:
            let start = cal.startOfDay(for: cal.date(byAdding: .month, value: -1, to: now)!)
            let end = cal.startOfDay(for: now)
            return (start, end)
        case .quarterly:
            let start = cal.startOfDay(for: cal.date(byAdding: .month, value: -3, to: now)!)
            let end = cal.startOfDay(for: now)
            return (start, end)
        case .yearly:
            let start = cal.startOfDay(for: cal.date(byAdding: .year, value: -1, to: now)!)
            let end = cal.startOfDay(for: now)
            return (start, end)
        case .custom:
            return (nil, nil)
        case .allTime:
            return (nil, nil)
        }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Color(hex: "D4E1E8")!.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    Button(action: { onBack() }) {
                        Image(systemName: "chevron.left")
                            .font(.title2)
                            .padding(.leading, 8)
                            .foregroundColor(Color(hex: "2A0800")!)
                    }
                    .padding(.trailing, 8)
                    Spacer(minLength: 0)
                    Text(category.name)
                        .font(.system(size: 28, weight: .bold))
                        .foregroundColor(Color(hex: "2A0800")!)
                        .frame(maxWidth: .infinity, alignment: .center)
                    Spacer(minLength: 0)
                    Button(action: { showDeleteAlert = true }) {
                        Image(systemName: "trash")
                            .font(.title2)
                            .foregroundColor(Color.red)
                            .padding(.trailing, 16)
                    }
                }
                .padding(.top)
                Picker("期間", selection: $selectedPeriod) {
                    ForEach(Goal.Period.allCases) { period in
                        Text(period.rawValue).tag(period)
                    }
                }
                .pickerStyle(SegmentedPickerStyle())
                .padding(.horizontal)
                .padding(.top, 16)
                List {
                    ForEach(filteredGoals) { goal in
                        HStack {
                            Button(action: {
                                if let idx = goals.firstIndex(where: { $0.id == goal.id }) {
                                    goals[idx].isCompleted.toggle()
                                }
                            }) {
                                Image(systemName: goal.isCompleted ? "checkmark.square.fill" : "square")
                                    .foregroundColor(goal.isCompleted ? .green : Color(hex: "2A0800")!)
                            }
                            .buttonStyle(PlainButtonStyle())
                            
                            // タイトルのインライン編集
                            VStack(alignment: .leading, spacing: 4) {
                                if inlineEditingGoalId == goal.id {
                                    TextField("タイトル", text: Binding(
                                        get: { inlineEditingTitle },
                                        set: { inlineEditingTitle = $0 }
                                    ))
                                    .font(.system(size: 18, weight: .bold))
                                    .textFieldStyle(.roundedBorder)
                                    .focused($isInlineTitleFocused)
                                    .onSubmit { commitInlineEdit(for: goal) }
                                    .submitLabel(.done)
                                    .onAppear {
                                        inlineEditingTitle = goal.title
                                        DispatchQueue.main.async { isInlineTitleFocused = true }
                                    }
                                    .onChange(of: isInlineTitleFocused) { focused in
                                        if !focused && inlineEditingGoalId == goal.id {
                                            commitInlineEdit(for: goal)
                                        }
                                    }
                                } else {
                                    Text(goal.title)
                                        .font(.system(size: 18, weight: .bold))
                                        .foregroundColor(Color(hex: "2A0800")!)
                                }
                                
                                // 期限表示
                                Text("期限: \(shortDateString(date: goal.endDate))")
                                    .font(.caption)
                                    .foregroundColor(.gray)
                                
                                // ご褒美とポイント目標の表示
                                if let reward = goal.reward {
                                    VStack(alignment: .leading, spacing: 2) {
                                        // ご褒美の説明
                                        HStack {
                                            Image(systemName: "gift.fill")
                                                .font(.caption)
                                                .foregroundColor(.orange)
                                            Text(reward.description)
                                                .font(.caption)
                                                .foregroundColor(Color(hex: "2A0800")!)
                                        }
                                        .onTapGesture {
                                            print("DEBUG: CurrentGoalsView ご褒美タップ - goal.title: \(goal.title)")
                                            print("DEBUG: CurrentGoalsView ご褒美タップ - goal.reward: \(goal.reward?.description ?? "nil")")
                                            goalToEditReward = goal
                                            print("DEBUG: CurrentGoalsView ご褒美タップ後 - goalToEditReward: \(goalToEditReward?.title ?? "nil")")
                                        }
                                        
                                        // ポイント目標とタスクテンプレート
                                        if !reward.taskTemplates.isEmpty {
                                            let totalPoints = reward.taskTemplates.reduce(0) { $0 + $1.pointsToEarn }
                                            let currentPointsRaw = calculateCurrentPoints(for: goal, templates: reward.taskTemplates)
                                            let currentPoints = Double(currentPointsRaw) / 2.0  // 内部値を0.5で割って表示
                                            
                                            HStack {
                                                Image(systemName: "star.fill")
                                                    .font(.caption)
                                                    .foregroundColor(.yellow)
                                                Text("\(String(format: "%.1f", currentPoints))/\(totalPoints)ポイント")
                                                    .font(.caption)
                                                    .foregroundColor(Color(hex: "2A0800")!)
                                            }
                                            
                                            // タスクテンプレート名の表示
                                            VStack(alignment: .leading, spacing: 1) {
                                                ForEach(reward.taskTemplates, id: \.id) { template in
                                                    let templateCurrentPointsRaw = calculateTemplatePoints(for: goal, template: template)
                                                    let templateCurrentPoints = Double(templateCurrentPointsRaw) / 2.0  // 内部値を0.5で割って表示
                                                    HStack {
                                                        Text("• \(template.templateTitle)")
                                                            .font(.caption2)
                                                            .foregroundColor(Color(hex: "2A0800")!.opacity(0.8))
                                                        Spacer()
                                                        Text("\(String(format: "%.1f", templateCurrentPoints))/\(template.pointsToEarn)")
                                                            .font(.caption2)
                                                            .foregroundColor(Color(hex: "2A0800")!.opacity(0.8))
                                                    }
                                                }
                                            }
                                            .padding(.top, 1)
                                        }
                                    }
                                    .padding(.top, 2)
                                }
                            }
                            .onLongPressGesture {
                                inlineEditingGoalId = goal.id
                            }
                            
                            HStack {
                            Spacer()
                                Text(goal.categoryName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "未分類" : goal.categoryName)
                                    .font(.caption)
                                    .padding(6)
                                    .background(Color(hex: "D4E1E8")!.opacity(0.5))
                                    .cornerRadius(8)
                            }
                            .onTapGesture {
                                goalToChangeCategory = goal
                                showCategoryChangeSheet = true
                            }
                            .onLongPressGesture {
                                goalToChangeCategory = goal
                                showCategoryChangeSheet = true
                            }
                        }
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                if let idx = goals.firstIndex(where: { $0.id == goal.id }) {
                                    goals.remove(at: idx)
                                }
                            } label: {
                                Label("削除", systemImage: "trash")
                            }
                        }
                    }
                    .listRowBackground(Color.white.opacity(0.5))
                }
                .scrollContentBackground(.hidden)
                .listStyle(PlainListStyle())
                .padding(.bottom, 80) // ボタン分の余白
            }
            HStack {
                Spacer(minLength: 16)
                Button(action: { showAddSheet = true }) {
                    HStack {
                        Image(systemName: "plus.circle.fill")
                            .font(.title)
                        Text("目標を追加")
                            .font(.system(size: 18, weight: .bold))
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color(hex: "2A0800")!)
                    .cornerRadius(16)
                }
                Spacer(minLength: 16)
            }
            .padding(.bottom, 24)
        }
        .overlay(
            Group {
                if showAddSheet {
                    ZStack {
                        // 目標追加シート（画面全体）
            GoalAddSheet(category: category, goalCategories: goalCategories, onSave: { newGoals in
                goals.append(contentsOf: newGoals)
                showAddSheet = false
            }, onAddCategory: { newCategory in
                if !goalCategories.contains(where: { $0.name == newCategory.name }) {
                    var categoryToAdd = newCategory
                    categoryToAdd.isHidden = false
                    goalCategories.append(categoryToAdd)
            }
                        }, onCancel: {
                            showAddSheet = false
                        })
                        .ignoresSafeArea(.all, edges: .bottom) // 下部のタブバー以外は無視
                        .background(Color(hex: "D4E1E8")!) // 背景色を統一
                        
                        // タブバーエリアを最前面に表示
                        VStack {
                            Spacer()
                            Rectangle()
                                .fill(Color.clear)
                                .frame(height: 100) // タブバーの高さ
                                .allowsHitTesting(false) // タップイベントを無効化
                        }
                    }
                }
            }
        )
        .sheet(isPresented: $showCategoryChangeSheet) {
            CategoryChangeSheet(
                goal: goalToChangeCategory,
                goalCategories: goalCategories,
                onSave: { newCategoryName in
                    if let goal = goalToChangeCategory,
                       let idx = goals.firstIndex(where: { $0.id == goal.id }) {
                        goals[idx].categoryName = newCategoryName
                    }
                    showCategoryChangeSheet = false
                    goalToChangeCategory = nil
                },
                onCancel: {
                    showCategoryChangeSheet = false
                    goalToChangeCategory = nil
                }
            )
        }
        .sheet(item: $goalToEditReward) { goal in
            RewardEditSheet(
                goal: goal,
                onSave: { updatedGoal in
                    if let idx = goals.firstIndex(where: { $0.id == goal.id }) {
                        goals[idx] = updatedGoal
                    }
                    goalToEditReward = nil
                },
                onCancel: {
                    goalToEditReward = nil
                }
            )
        }
        // 編集画面は廃止
        .alert("カテゴリーを非表示にする", isPresented: $showDeleteAlert) {
            Button("キャンセル", role: .cancel) { }
            Button("非表示にする", role: .destructive) {
                // カテゴリーを非表示にする（名前で比較）
                for i in goalCategories.indices {
                    if goalCategories[i].name == category.name {
                        goalCategories[i].isHidden = true
                        break
                    }
                }
                
                // このカテゴリーの目標も非表示にする
                for i in goals.indices {
                    if goals[i].categoryName == category.name {
                        goals[i].isHidden = true
                    }
                }
                
                onBack()
            }
        } message: {
            Text("「\(category.name)」カテゴリーとそのカテゴリーの目標を非表示にします。\n\n分析タブのデータは残りますが、このカテゴリーは目標一覧から表示されなくなります。\n\nこの操作は取り消せません。")
        }
        .onChange(of: goals) { _ in
            print("DEBUG: GoalTabView - goals変更検知")
            print("DEBUG: GoalTabView - goals count: \(goals.count)")
            print("DEBUG: GoalTabView - 最初の目標のisCompleted: \(goals.first?.isCompleted ?? false)")
            // goalsが変更された時に確実に再計算
        }
    }
    private func commitInlineEdit(for goal: Goal) {
        let trimmed = inlineEditingTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty, let idx = goals.firstIndex(where: { $0.id == goal.id }) {
            goals[idx].title = trimmed
        }
        inlineEditingGoalId = nil
        isInlineTitleFocused = false
    }
    private func shortDateString(date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ja_JP")
        formatter.dateFormat = "yy年M月d日"
        return formatter.string(from: date)
    }
    
    // 目標の現在のポイントを計算
    private func calculateCurrentPoints(for goal: Goal, templates: [RewardTaskTemplate]) -> Int {
        let calendar = Calendar.current
        let startDate = calendar.startOfDay(for: goal.startDate)
        let endDate = calendar.startOfDay(for: goal.endDate)
        
        var totalPoints = 0
        
        for template in templates {
            totalPoints += calculateTemplatePoints(for: goal, template: template)
        }
        
        return totalPoints
    }
    
    // 特定のテンプレートの現在のポイントを計算
    private func calculateTemplatePoints(for goal: Goal, template: RewardTaskTemplate) -> Int {
        let calendar = Calendar.current
        let startDate = calendar.startOfDay(for: goal.startDate)
        let endDate = calendar.startOfDay(for: goal.endDate)
        
        var points = 0
        
        // 目標期間内のスケジュールを検索
        for (date, schedules) in allSchedules {
            if date >= startDate && date <= endDate {
                for schedule in schedules {
                    // テンプレートのタイトルと一致するスケジュールを探す
                    if schedule.title == template.templateTitle {
                        // スケジュールのステータスに基づいてポイントを計算
                        switch schedule.status {
                        case .completed:
                            points += 2  // 完了: 2ポイント（表示時に1ポイント）
                        case .delayed:
                            points += 1  // 遅延: 1ポイント（表示時に0.5ポイント）
                        case .failed, .notStarted, .none:
                            break
                        }
                    }
                }
            }
        }
        
        return points
    }
}

// GoalAddSheet用のiOS純正カレンダー画面


struct GoalAddSheet: View {
    @State private var inputs: [GoalInput] = [GoalInput(title: "", startDate: Calendar.current.startOfDay(for: Date()), endDate: Calendar.current.startOfDay(for: Calendar.current.date(byAdding: .day, value: 7, to: Date())!), customDays: 10, categoryName: "")]
    let category: GoalCategory
    let goalCategories: [GoalCategory]
    var onSave: ([Goal]) -> Void
    var onAddCategory: (GoalCategory) -> Void
    var onCancel: (() -> Void)? = nil
    @Environment(\.presentationMode) var presentationMode
    @State private var showAddCategoryAlert = false
    @State private var newCategoryName = ""
    @State private var showRewardSheet = false
    @State private var currentRewardInput: GoalInput? = nil

    struct GoalInput: Identifiable {
        let id = UUID()
        var title: String
        var period: Goal.Period = .weekly
        var startDate: Date
        var endDate: Date
        var customDays: Int = 10 // カスタム日数
        var categoryName: String = ""
        var reward: GoalReward? = nil
        init(title: String, period: Goal.Period = .weekly, startDate: Date = Calendar.current.startOfDay(for: Date()), endDate: Date = Calendar.current.startOfDay(for: Calendar.current.date(byAdding: .day, value: 7, to: Date())!), customDays: Int = 10, categoryName: String = "", reward: GoalReward? = nil) {
            self.title = title
            self.period = period
            self.startDate = startDate
            self.endDate = endDate
            self.customDays = customDays
            self.categoryName = categoryName
            self.reward = reward
        }
    }

    // 日本語日付フォーマッタ
    private var jpDateFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ja_JP")
        formatter.dateFormat = "yyyy年M月d日"
        return formatter
    }

    var body: some View {
        ZStack {
            Color(hex: "D4E1E8")!.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 8) {
                    Text("目標を追加")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundColor(Color(hex: "2A0800"))
                        .padding(.top, 20)
                        .padding(.bottom, 0)
                    ForEach(Array($inputs.enumerated()), id: \.element.id) { index, $input in
                        ZStack(alignment: .topLeading) {
                            // 白ブロック本体
                            VStack(alignment: .leading, spacing: 16) {
                                 // バツボタンを白ブロックの内側左上に配置（最初の目標欄以外）
                                 if index > 0 {
                                     HStack {
                                         Button(action: {
                                             if let idx = inputs.firstIndex(where: { $0.id == input.id }) {
                                                 inputs.remove(at: idx)
                                             }
                                         }) {
                                             ZStack {
                                                 Circle()
                                                     .fill(Color.red)
                                                     .frame(width: 28, height: 28)
                                                 Image(systemName: "xmark")
                                                     .font(.system(size: 14, weight: .bold))
                                                     .foregroundColor(.white)
                                             }
                                         }
                                         Spacer()
                                     }
                                     .padding(.bottom, 8)
                                 }
                                 
                                 // タイトル
                                 TextField("タイトル", text: $input.title)
                                     .font(.system(size: 18))
                                     .padding(10)
                                     .background(Color(.systemGray6))
                                     .cornerRadius(10)
                                 
                                 // カテゴリー選択
                                 HStack {
                                     Text("カテゴリー")
                                         .font(.system(size: 16, weight: .bold))
                                         .foregroundColor(Color(hex: "2A0800"))
                                     Spacer()
                                     Menu {
                                         let visibleCategories = goalCategories.filter { !$0.isHidden }
                                         if visibleCategories.isEmpty {
                                             Text("カテゴリーがありません")
                                                 .foregroundColor(.gray)
                                         } else {
                                             ForEach(visibleCategories, id: \.id) { category in
                                                 Button(action: {
                                                     input.categoryName = category.name
                                                 }) {
                                                     HStack {
                                                         Text(category.name)
                                                         if input.categoryName == category.name {
                                                             Image(systemName: "checkmark")
                                                         }
                                                     }
                                                 }
                                             }
                                         }
                                         Divider()
                                         Button("新しいカテゴリーを追加") {
                                             showAddCategoryAlert = true
                                         }
                                     } label: {
                                         Text(input.categoryName.isEmpty ? "カテゴリーを選択" : input.categoryName)
                                             .font(.system(size: 16))
                                             .foregroundColor(input.categoryName.isEmpty ? .gray : Color(hex: "2A0800"))
                                             .padding(.horizontal, 12)
                                             .padding(.vertical, 8)
                                             .background(Color(.systemGray6))
                                             .cornerRadius(8)
                                     }
                                 }
                                 

                                 
                                 // 日付・期間
                                 HStack {
                                     Text("開始日")
                                         .font(.system(size: 16, weight: .bold))
                                         .foregroundColor(Color(hex: "2A0800"))
                                     Spacer()
                                    DatePicker(
                                        "",
                                        selection: $input.startDate,
                                        displayedComponents: .date
                                    )
                                    .datePickerStyle(CompactDatePickerStyle())
                                .labelsHidden()
                                         .accentColor(Color(hex: "2A0800"))
                                    .environment(\.locale, Locale(identifier: "ja_JP"))
                                    .onChange(of: input.startDate) { newDate in
                                        // 終了日も更新
                                        let dayStart = Calendar.current.startOfDay(for: newDate)
                                        if input.period == .custom {
                                            input.endDate = Calendar.current.date(byAdding: .day, value: input.customDays, to: dayStart) ?? dayStart
                                        } else {
                                            input.endDate = calcEndDate(start: dayStart, period: input.period)
                                        }
                                    }
                                 }
                            Picker("期間", selection: $input.period) {
                                ForEach(Goal.Period.allCases.filter { $0 != .allTime }, id: \.self) { p in
                                    Text(p.rawValue).tag(p)
                                }
                            }
                                 .pickerStyle(SegmentedPickerStyle())
                                 .accentColor(Color(hex: "2A0800"))
                                 .padding(.vertical, 4)
                            .onChange(of: input.period) { newPeriod in
                                let dayStart = Calendar.current.startOfDay(for: input.startDate)
                                if newPeriod == .custom {
                                    input.endDate = Calendar.current.date(byAdding: .day, value: input.customDays, to: dayStart) ?? dayStart
                                } else if newPeriod != .custom {
                                    input.endDate = calcEndDate(start: dayStart, period: newPeriod)
                                }
                            }
                            if input.period == .custom {
                                HStack {
                                    Text("期間を指定")
                                        .font(.subheadline)
                                    TextField("日数", value: $input.customDays, formatter: NumberFormatter())
                                        .keyboardType(.numberPad)
                                        .frame(width: 60)
                                        .textFieldStyle(RoundedBorderTextFieldStyle())
                                        .onChange(of: input.customDays) { newDays in
                                            let dayStart = Calendar.current.startOfDay(for: input.startDate)
                                            input.endDate = Calendar.current.date(byAdding: .day, value: newDays, to: dayStart) ?? dayStart
                                        }
                                    Text("日間")
                                }
                                .padding(.vertical, 4)
                                Text("終了日: " + jpDateFormatter.string(from: input.endDate))
                                    .font(.caption)
                                    .foregroundColor(.gray)
                            }
                                 
                                 // ご褒美設定ボタン
                                 Button(action: {
                                     currentRewardInput = input
                                     showRewardSheet = true
                                 }) {
                                     HStack {
                                         Image(systemName: input.reward != nil ? "gift.fill" : "gift")
                                             .foregroundColor(input.reward != nil ? .orange : .gray)
                                         Text(input.reward != nil ? "ご褒美を編集" : "ご褒美を設定")
                                             .foregroundColor(input.reward != nil ? Color(hex: "2A0800") : .gray)
                                         Spacer()
                                         if input.reward != nil {
                                             Text("設定済み")
                                                 .font(.caption)
                                                 .foregroundColor(.green)
                                         }
                                     }
                                     .padding(10)
                                     .background(Color(.systemGray6))
                                     .cornerRadius(10)
                    }
                }
                         }
                        .padding()
                        .background(Color.white)
                        .cornerRadius(20)
                        .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 4)
                        .padding(.horizontal, 24)
                        .padding(.top, 8)
                 }
                 .padding(.top, 40)
                                            Button(action: { inputs.append(GoalInput(title: "", categoryName: "", reward: nil)) }) {
                        HStack {
                            Image(systemName: "plus")
                            Text("目標欄を追加")
            }
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(Color(hex: "2A0800"))
                        .padding()
                        .frame(maxWidth: .infinity)
                        .background(Color.white)
                        .cornerRadius(16)
                        .shadow(color: Color.black.opacity(0.08), radius: 4, x: 0, y: 2)
                        .padding(.horizontal, 48)
                    }
                    HStack(spacing: 24) {
                        Button(action: { 
                            if let onCancel = onCancel {
                                onCancel()
                            } else {
                                presentationMode.wrappedValue.dismiss()
                            }
                        }) {
                            Text("キャンセル")
                                .font(.system(size: 20, weight: .bold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity, minHeight: 56)
                                .background(Color(hex: "2A0800"))
                                .cornerRadius(22)
                        }
                        Button(action: {
                    let newGoals = inputs.filter { !$0.title.isEmpty }.map { input in
                        Goal(
                            title: input.title,
                            startDate: input.startDate,
                            endDate: input.endDate,
                            period: input.period,
                                    categoryName: input.categoryName.isEmpty ? category.name : input.categoryName,
                                    reward: input.reward
                        )
                    }
                    onSave(newGoals)
                    presentationMode.wrappedValue.dismiss()
                        }) {
                            Text("保存")
                                .font(.system(size: 20, weight: .bold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity, minHeight: 56)
                                .background(Color(hex: "2A0800"))
                                .cornerRadius(22)
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 32)
                }
            }
        }
        .alert("新しいカテゴリーを追加", isPresented: $showAddCategoryAlert) {
            TextField("カテゴリー名", text: $newCategoryName)
            Button("追加") {
                if !newCategoryName.isEmpty {
                    // 新しいカテゴリーを作成して親に通知
                    let newCategory = GoalCategory(name: newCategoryName)
                    onAddCategory(newCategory)
                    // 最初の入力欄に新しいカテゴリーを設定
                    if !inputs.isEmpty {
                        inputs[0].categoryName = newCategoryName
                    }
                    newCategoryName = ""
                }
            }
            Button("キャンセル", role: .cancel) {
                newCategoryName = ""
            }
        } message: {
            Text("仕事、趣味、恋愛など目標をカテゴリー分けできます。\n追加したいカテゴリー名を入力してください")
        }
        .sheet(isPresented: $showRewardSheet) {
            GoalRewardSheet(
                reward: currentRewardInput?.reward,
                onSave: { newReward in
                    if let input = currentRewardInput,
                       let idx = inputs.firstIndex(where: { $0.id == input.id }) {
                        inputs[idx].reward = newReward
                    }
                    showRewardSheet = false
                    currentRewardInput = nil
                },
                onCancel: {
                    showRewardSheet = false
                    currentRewardInput = nil
                }
            )
        }

    }

    private func calcEndDate(start: Date, period: Goal.Period) -> Date {
        let cal = Calendar.current
        switch period {
        case .weekly:
            let startDay = cal.startOfDay(for: start)
            return cal.date(byAdding: .day, value: 7, to: startDay) ?? startDay // +7日で1週間
        case .monthly:
            return cal.date(byAdding: .month, value: 1, to: start) ?? start
        case .quarterly:
            return cal.date(byAdding: .month, value: 3, to: start) ?? start
        case .yearly:
            return cal.date(byAdding: .year, value: 1, to: start) ?? start
        case .custom:
            return start
        case .allTime:
            return start
        }
    }
}

struct GoalRewardSheet: View {
    let reward: GoalReward?
    let onSave: (GoalReward?) -> Void
    let onCancel: () -> Void
    @Environment(\.dismiss) var dismiss
    
    @State private var rewardDescription: String = ""
    @State private var selectedTemplates: [RewardTaskTemplate] = []
    @State private var showTemplatePicker = false
    @StateObject private var taskTemplateManager = TaskTemplateManager.shared
    
    var body: some View {
        ZStack {
            Color(hex: "D4E1E8")!.ignoresSafeArea()
            VStack(spacing: 0) {
                // ヘッダー
                HStack {
                    Button("キャンセル") { onCancel() }
                        .foregroundColor(Color(hex: "2A0800"))
                    Spacer()
                    Text("ご褒美を設定")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(Color(hex: "2A0800"))
                    Spacer()
                    Button("保存") {
                        let newReward = GoalReward(
                            description: rewardDescription,
                            taskTemplates: selectedTemplates
                        )
                        onSave(newReward)
                    }
                    .disabled(rewardDescription.isEmpty)
                    .foregroundColor(rewardDescription.isEmpty ? .gray : Color(hex: "2A0800"))
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 20)
                
                ScrollView {
                    VStack(spacing: 24) {
                        // ご褒美の説明
                        VStack(alignment: .leading, spacing: 8) {
                            Text("ご褒美の説明")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(Color(hex: "2A0800"))
                            TextField("例：お気に入りのケーキを食べる", text: $rewardDescription)
                                .font(.system(size: 16))
                                .padding(10)
                                .background(Color.white)
                                .cornerRadius(10)
                        }
                        .padding(.horizontal, 24)
                        
                        // タスクテンプレート選択
                        VStack(alignment: .leading, spacing: 16) {
                            HStack {
                                Text("タスクテンプレート")
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundColor(Color(hex: "2A0800"))
                                Spacer()
                                Button(action: { showTemplatePicker = true }) {
                                    HStack {
                                        Image(systemName: "plus.circle.fill")
                                        Text("追加")
                                    }
                                    .foregroundColor(Color(hex: "2A0800"))
                                }
                            }
                            
                            if selectedTemplates.isEmpty {
                                Text("この画面では目標を達成した際に得られるご褒美と、\nご褒美を得るためにタスクで何ポイント獲得するのかを設定できます。")
                                    .font(.system(size: 14))
                                    .foregroundColor(.gray)
                                    .multilineTextAlignment(.center)
                                    .padding()
                                    .frame(maxWidth: .infinity)
                                    .background(Color.white)
                                    .cornerRadius(10)
                            } else {
                                ForEach(selectedTemplates) { template in
                                    RewardTaskTemplateRow(
                                        template: template,
                                        onDelete: {
                                            selectedTemplates.removeAll { $0.id == template.id }
                                        },
                                        onPointsChange: { newPoints in
                                            if let idx = selectedTemplates.firstIndex(where: { $0.id == template.id }) {
                                                selectedTemplates[idx].pointsToEarn = newPoints
                                            }
                                        }
                                    )
                                }
                            }
                        }
                        .padding(.horizontal, 24)
                        
                        Spacer(minLength: 100)
                    }
                }
            }
        }
        .sheet(isPresented: $showTemplatePicker) {
            TaskTemplateSelectionView(
                templateManager: taskTemplateManager,
                onSelect: { template in
                let rewardTemplate = RewardTaskTemplate(
                    templateId: template.id,
                    templateTitle: template.title,
                    pointsToEarn: 10
                )
                selectedTemplates.append(rewardTemplate)
                showTemplatePicker = false
                },
                showAddButton: false,
                enableEdit: false
            )
        }
        .onAppear {
            if let reward = reward {
                rewardDescription = reward.description
                selectedTemplates = reward.taskTemplates
            }
        }
    }
}

struct RewardTaskTemplateRow: View {
    let template: RewardTaskTemplate
    let onDelete: () -> Void
    let onPointsChange: (Int) -> Void
    
    @State private var points: Int
    
    init(template: RewardTaskTemplate, onDelete: @escaping () -> Void, onPointsChange: @escaping (Int) -> Void) {
        self.template = template
        self.onDelete = onDelete
        self.onPointsChange = onPointsChange
        self._points = State(initialValue: template.pointsToEarn)
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(template.templateTitle)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(Color(hex: "2A0800"))
                Spacer()
                Button(action: onDelete) {
                    Image(systemName: "trash")
                        .foregroundColor(.red)
                }
            }
            
            HStack {
                Text("獲得ポイント:")
                    .font(.system(size: 14))
                    .foregroundColor(.gray)
                TextField("ポイント", value: $points, formatter: NumberFormatter())
                    .keyboardType(.numberPad)
                    .frame(width: 80)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                    .onChange(of: points) { newPoints in
                        onPointsChange(newPoints)
                    }
                Text("pt")
                    .font(.system(size: 14))
                    .foregroundColor(.gray)
            }
        }
        .padding()
        .background(Color.white)
        .cornerRadius(10)
    }
}

struct GoalEditSheet: View {
    @State var goal: Goal
    let onSave: (Goal) -> Void
    let onDelete: (Goal) -> Void
    let onCancel: () -> Void
    let allSchedules: [Date: [Schedule]]
    let goalCategories: [GoalCategory]
    @Environment(\.presentationMode) var presentationMode
    var isSimple: Bool = false
    
    // メモ連動用のキー
    private var memoKey: String {
        "goal_memo_\(goal.id.uuidString)"
    }
    
    var body: some View {
        ZStack {
            Color(hex: "D4E1E8")!
                .ignoresSafeArea()
            
            ScrollView {
                VStack(spacing: 24) {
                    // タイトル
                                            Text("目標を編集")
                            .font(.system(size: 28, weight: .bold))
                            .foregroundColor(Color(hex: "2A0800")!)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 32)
                        .padding(.bottom, 8)
                    
                if isSimple {
                        // シンプルモード（達成状態とメモのみ）
                        VStack(alignment: .leading, spacing: 16) {
                            Text("達成状態")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(Color(hex: "2A0800")!)
                        Toggle(isOn: $goal.isCompleted) {
                            Text(goal.isCompleted ? "達成済み" : "未達成")
                                    .font(.system(size: 16))
                                    .foregroundColor(Color(hex: "2A0800")!)
                            }
                            .toggleStyle(SwitchToggleStyle(tint: Color(hex: "2A0800")!))
                        }
                        .padding()
                        .background(Color.white)
                        .cornerRadius(20)
                        .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 4)
                        .padding(.horizontal, 24)
                        
                        VStack(alignment: .leading, spacing: 16) {
                            Text("メモ")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(Color(hex: "2A0800"))
                        TextField("メモ（任意）", text: $goal.memo)
                                .font(.system(size: 16))
                                .padding(10)
                                .background(Color(.systemGray6))
                                .cornerRadius(10)
                                .onChange(of: goal.memo) { newMemo in
                                    // メモが変更された時にUserDefaultsに保存
                                    UserDefaults.standard.set(newMemo, forKey: memoKey)
                                }
                    }
                        .padding()
                        .background(Color.white)
                        .cornerRadius(20)
                        .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 4)
                        .padding(.horizontal, 24)
                } else {
                        // フル編集モード
                        VStack(alignment: .leading, spacing: 16) {
                            Text("タイトル")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(Color(hex: "2A0800")!)
                        TextField("目標タイトル", text: $goal.title)
                                .font(.system(size: 18))
                                .padding(10)
                                .background(Color(.systemGray6))
                                .cornerRadius(10)
                        }
                        .padding()
                        .background(Color.white)
                        .cornerRadius(20)
                        .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 4)
                        .padding(.horizontal, 24)
                        
                        VStack(alignment: .leading, spacing: 16) {
                            Text("期間")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(Color(hex: "2A0800")!)
                        Picker("期間", selection: $goal.period) {
                            ForEach(Goal.Period.allCases) { p in
                                Text(p.rawValue).tag(p)
                            }
                        }
                        .pickerStyle(SegmentedPickerStyle())
                            .accentColor(Color(hex: "2A0800")!)
                        }
                        .padding()
                        .background(Color.white)
                        .cornerRadius(20)
                        .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 4)
                        .padding(.horizontal, 24)
                        
                        VStack(alignment: .leading, spacing: 16) {
                            Text("カテゴリー")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(Color(hex: "2A0800")!)
                        Picker("カテゴリー", selection: $goal.categoryName) {
                            ForEach(goalCategories, id: \.name) { category in
                                Text(category.name).tag(category.name)
                            }
                        }
                        .pickerStyle(MenuPickerStyle())
                        .accentColor(Color(hex: "2A0800")!)
                    }
                        .padding()
                        .background(Color.white)
                        .cornerRadius(20)
                        .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 4)
                        .padding(.horizontal, 24)
                        
                        VStack(alignment: .leading, spacing: 16) {
                            Text("開始日")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(Color(hex: "2A0800")!)
                        DatePicker("開始日", selection: $goal.startDate, displayedComponents: .date)
                                .accentColor(Color(hex: "2A0800")!)
                            .onChange(of: goal.startDate) { _ in
                                updateEndDate()
                            }
                    }
                        .padding()
                        .background(Color.white)
                        .cornerRadius(20)
                        .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 4)
                        .padding(.horizontal, 24)
                        
                        VStack(alignment: .leading, spacing: 16) {
                            Text("終了日")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(Color(hex: "2A0800")!)
                    if goal.period == .custom {
                            DatePicker("終了日", selection: $goal.endDate, displayedComponents: .date)
                                    .accentColor(Color(hex: "2A0800")!)
                    } else {
                            Text(shortDateString(date: goal.endDate))
                                    .font(.system(size: 16))
                                .foregroundColor(.gray)
                                    .padding(10)
                                    .background(Color(.systemGray6))
                                    .cornerRadius(10)
                        }
                    }
                        .padding()
                        .background(Color.white)
                        .cornerRadius(20)
                        .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 4)
                        .padding(.horizontal, 24)
                        
                        VStack(alignment: .leading, spacing: 16) {
                            Text("メモ")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(Color(hex: "2A0800")!)
                        TextField("メモ（任意）", text: $goal.memo)
                                .font(.system(size: 16))
                                .padding(10)
                                .background(Color(.systemGray6))
                                .cornerRadius(10)
                                .onChange(of: goal.memo) { newMemo in
                                    // メモが変更された時にUserDefaultsに保存
                                    UserDefaults.standard.set(newMemo, forKey: memoKey)
                                }
                        }
                        .padding()
                        .background(Color.white)
                        .cornerRadius(20)
                        .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 4)
                        .padding(.horizontal, 24)
                    }
                    
                    // ご褒美セクション
                    if let reward = goal.reward {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("ご褒美")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(Color(hex: "2A0800")!)
                            
                            // ご褒美の内容を表示
                            Text(reward.description)
                                .font(.system(size: 16))
                                .foregroundColor(Color(hex: "2A0800")!)
                                .padding(.vertical, 4)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            
                            // タスクテンプレートが設定されている場合のみポイント集計を表示
                            if !reward.taskTemplates.isEmpty {
                                Divider()
                                    .padding(.vertical, 8)
                                
                                Text("タスクテンプレート別ポイント集計")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundColor(Color(hex: "2A0800")!.opacity(0.8))
                                
                                ForEach(reward.taskTemplates, id: \.templateId) { template in
                                    let totalPoints = allSchedules.values
                                        .flatMap { $0 }
                                        .filter { schedule in
                                            // テンプレート名が含まれている
                                            schedule.title.contains(template.templateTitle) &&
                                            // 目標の期間内のスケジュールのみ
                                            schedule.time >= goal.startDate &&
                                            schedule.time <= goal.endDate
                                        }
                                        .reduce(0.0) { $0 + $1.pointsEarned }
                                    HStack {
                                        Text(template.templateTitle)
                                            .font(.system(size: 14))
                                        Spacer()
                                        Text("\(Int(totalPoints))/\(template.pointsToEarn)pt")
                                            .font(.system(size: 14, weight: .bold))
                                            .foregroundColor(Color(hex: "2A0800")!)
                                    }
                                    .padding(.vertical, 2)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.white)
                        .cornerRadius(20)
                        .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 4)
                        .padding(.horizontal, 24)
                    }
                    
                    // 削除ボタン
                    VStack(alignment: .leading, spacing: 16) {
                        Button(action: {
                        onDelete(goal)
                            presentationMode.wrappedValue.dismiss()
                        }) {
                        HStack {
                            Image(systemName: "trash")
                            Text("この目標を削除")
                        }
                        .foregroundColor(.red)
                            .font(.system(size: 16))
                }
            }
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.white)
                    .cornerRadius(20)
                    .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 4)
                    .padding(.horizontal, 24)
                    
                    Spacer(minLength: 24)
                    
                    // 下部ボタン
                    HStack(spacing: 24) {
                        Button(action: {
                            onCancel()
                            presentationMode.wrappedValue.dismiss()
                        }) {
                            Text("キャンセル")
                                .font(.system(size: 22, weight: .bold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity, minHeight: 56)
                                .background(Color(hex: "2A0800"))
                                .cornerRadius(16)
                        }
                        
                        Button(action: {
                    onSave(goal)
                            presentationMode.wrappedValue.dismiss()
                        }) {
                            Text("保存")
                                .font(.system(size: 22, weight: .bold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity, minHeight: 56)
                                .background((!isSimple && goal.title.isEmpty) ? Color.gray : Color(hex: "2A0800"))
                                .cornerRadius(16)
                        }
                        .disabled(!isSimple && goal.title.isEmpty)
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 24)
                }
            }
        }
        .onChange(of: goal.period) { _ in
            updateEndDate()
        }
        .onAppear {
            // メモをUserDefaultsから読み込む（即時）
            if let memo = UserDefaults.standard.string(forKey: memoKey) {
                goal.memo = memo
            }
            // データの簡易整合性チェック（即時）
            if goal.title.isEmpty && !isSimple {
                goal.title = "新しい目標"
            }
            if goal.startDate > goal.endDate {
                goal.endDate = goal.startDate
            }
        }
    }
    private func updateEndDate() {
        let cal = Calendar.current
        switch goal.period {
        case .weekly:
            goal.endDate = cal.date(byAdding: .day, value: 7, to: goal.startDate) ?? goal.startDate
        case .monthly:
            goal.endDate = cal.date(byAdding: .month, value: 1, to: goal.startDate) ?? goal.startDate
        case .quarterly:
            goal.endDate = cal.date(byAdding: .month, value: 3, to: goal.startDate) ?? goal.startDate
        case .yearly:
            goal.endDate = cal.date(byAdding: .year, value: 1, to: goal.startDate) ?? goal.startDate
        case .custom:
            break // ユーザーが選択
        case .allTime:
            break // 何もしない
        }
    }
    private func shortDateString(date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ja_JP")
        formatter.dateFormat = "yy年M月d日"
        return formatter.string(from: date)
    }
}

// GoalRowを追加
struct GoalRow: View {
    let goal: Goal
    @Binding var goals: [Goal]
    @Binding var editingGoal: Goal?
    @Binding var allSchedules: [Date: [Schedule]]
    let shortDateString: (Date) -> String
    @State private var isEditingTitle: Bool = false
    @State private var editingTitle: String = ""
    @FocusState private var isTitleFocused: Bool
    var body: some View {
        HStack {
            Button(action: {
                if let idx = goals.firstIndex(where: { $0.id == goal.id }) {
                    goals[idx].isCompleted.toggle()
                }
            }) {
                Image(systemName: goal.isCompleted ? "checkmark.square.fill" : "square")
                    .foregroundColor(goal.isCompleted ? .green : .gray)
            }
            .buttonStyle(PlainButtonStyle())
            VStack(alignment: .leading, spacing: 4) {
                if isEditingTitle {
                    TextField("タイトル", text: $editingTitle)
                        .font(.headline)
                        .textFieldStyle(.roundedBorder)
                        .focused($isTitleFocused)
                        .onSubmit { commitTitleEdit() }
                        .submitLabel(.done)
                        .onAppear {
                            editingTitle = goal.title
                            DispatchQueue.main.async { isTitleFocused = true }
                        }
                        .onChange(of: isTitleFocused) { focused in
                            if !focused && isEditingTitle { commitTitleEdit() }
                        }
                } else {
                Text(goal.title)
                    .font(.headline)
                }
                
                Text("期限: \(shortDateString(goal.endDate))")
                    .font(.caption)
                    .foregroundColor(.gray)
                
                // ご褒美とポイント目標の表示
                if let reward = goal.reward {
                    VStack(alignment: .leading, spacing: 2) {
                        // ご褒美の説明
                        HStack {
                            Image(systemName: "gift.fill")
                                .font(.caption)
                                .foregroundColor(.orange)
                            Text(reward.description)
                                .font(.caption)
                                .foregroundColor(Color(hex: "2A0800")!)
                        }
                        .onTapGesture {
                            // ご褒美編集は親のGoalTabViewで処理
                        }
                        
                        // ポイント目標とタスクテンプレート
                        if !reward.taskTemplates.isEmpty {
                            let totalPoints = reward.taskTemplates.reduce(0) { $0 + $1.pointsToEarn }
                            let currentPointsRaw = calculateCurrentPoints(for: goal, templates: reward.taskTemplates)
                            let currentPoints = Double(currentPointsRaw) / 2.0  // 内部値を0.5で割って表示
                            
                            HStack {
                                Text("\(String(format: "%.1f", currentPoints))/\(totalPoints)ポイント")
                                    .font(.caption)
                                    .foregroundColor(Color(hex: "2A0800")!)
                            }
                            
                            // タスクテンプレート名の表示
                            VStack(alignment: .leading, spacing: 1) {
                                ForEach(reward.taskTemplates, id: \.id) { template in
                                    let templateCurrentPointsRaw = calculateTemplatePoints(for: goal, template: template)
                                    let templateCurrentPoints = Double(templateCurrentPointsRaw) / 2.0  // 内部値を0.5で割って表示
                                    HStack {
                                        Text("• \(template.templateTitle)")
                                            .font(.caption2)
                                            .foregroundColor(Color(hex: "2A0800")!.opacity(0.8))
                                        Spacer()
                                        Text("\(String(format: "%.1f", templateCurrentPoints))/\(template.pointsToEarn)")
                                            .font(.caption2)
                                            .foregroundColor(Color(hex: "2A0800")!.opacity(0.8))
                                    }
                                }
                            }
                            .padding(.top, 1)
                        }
                    }
                    .padding(.top, 2)
                }
            }
            Spacer()
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .onLongPressGesture {
            isEditingTitle = true
        }
    }
    private func commitTitleEdit() {
        let trimmed = editingTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty, let idx = goals.firstIndex(where: { $0.id == goal.id }) {
            goals[idx].title = trimmed
        }
        isEditingTitle = false
    }
    
    // 目標の現在のポイントを計算
    private func calculateCurrentPoints(for goal: Goal, templates: [RewardTaskTemplate]) -> Int {
        let calendar = Calendar.current
        let startDate = calendar.startOfDay(for: goal.startDate)
        let endDate = calendar.startOfDay(for: goal.endDate)
        
        var totalPoints = 0
        
        for template in templates {
            totalPoints += calculateTemplatePoints(for: goal, template: template)
        }
        
        return totalPoints
    }
    
    // 特定のテンプレートの現在のポイントを計算
    private func calculateTemplatePoints(for goal: Goal, template: RewardTaskTemplate) -> Int {
        let calendar = Calendar.current
        let startDate = calendar.startOfDay(for: goal.startDate)
        let endDate = calendar.startOfDay(for: goal.endDate)
        
        var points = 0
        
        // 目標期間内のスケジュールを検索
        for (date, schedules) in allSchedules {
            if date >= startDate && date <= endDate {
                for schedule in schedules {
                    // テンプレートのタイトルと一致するスケジュールを探す
                    if schedule.title == template.templateTitle {
                        // スケジュールのステータスに基づいてポイントを計算
                        switch schedule.status {
                        case .completed:
                            points += 2  // 完了: 2ポイント（表示時に1ポイント）
                        case .delayed:
                            points += 1  // 遅延: 1ポイント（表示時に0.5ポイント）
                        case .failed, .notStarted, .none:
                            break
                        }
                    }
                }
            }
        }
        
        return points
    }
}

struct RenameGoalSheet: View {
    @State private var title: String
    let onSave: (String) -> Void
    @Environment(\.dismiss) var dismiss
    init(currentTitle: String, onSave: @escaping (String) -> Void) {
        self.onSave = onSave
        _title = State(initialValue: currentTitle)
    }
    var body: some View {
        ZStack {
            Color(hex: "D4E1E8")!.ignoresSafeArea()
            VStack(spacing: 24) {
                Text("タイトルを変更")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(Color(hex: "2A0800")!)
                    .padding(.top, 20)
                VStack(alignment: .leading, spacing: 12) {
                    Text("新しいタイトル")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(Color(hex: "2A0800")!)
                    TextField("タイトル", text: $title)
                        .font(.system(size: 18))
                        .padding(10)
                        .background(Color(.systemGray6))
                        .cornerRadius(10)
                }
                .padding()
                .background(Color.white)
                .cornerRadius(16)
                .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 4)
                HStack(spacing: 16) {
                    Button(action: { dismiss() }) {
                        Text("キャンセル")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(Color.red)
                            .cornerRadius(14)
                    }
                    Button(action: {
                        onSave(title)
                        dismiss()
                    }) {
                        Text("保存")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? Color.gray : Color(hex: "2A0800")!)
                            .cornerRadius(14)
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(.horizontal, 24)
                Spacer(minLength: 16)
            }
            .padding(.bottom, 24)
        }
    }
}

enum AnalysisPeriod: String, CaseIterable {
    case lastWeek = "1週間"
    case lastMonth = "1ヶ月"
    case last3Months = "3ヶ月"
    case lastYear = "1年"
    case custom = "指定"
    case allTime = "全期間"
    var dates: (start: Date, end: Date)? {
        let calendar = Calendar.current
        let now = Date()
        switch self {
        case .lastWeek:
            let start = calendar.date(byAdding: .day, value: -7, to: now)!
            return (start, now)
        case .lastMonth:
            let start = calendar.date(byAdding: .month, value: -1, to: now)!
            return (start, now)
        case .last3Months:
            let start = calendar.date(byAdding: .month, value: -3, to: now)!
            return (start, now)
        case .lastYear:
            let start = calendar.date(byAdding: .year, value: -1, to: now)!
            return (start, now)
        case .custom, .allTime:
            return nil
        }
    }
}

// 新規: GoalsBatchEditSheet
struct GoalsBatchEditSheet: View {
    @Binding var goals: [Goal]
    @Binding var allSchedules: [Date: [Schedule]]
    var onSave: ([Goal]) -> Void
    @Environment(\.presentationMode) var presentationMode
    @State private var commonMemo: String = ""
    @State private var initialGoals: [Goal] = []
    @State private var modifiedGoals: [Goal] = []
    let targetGoalIds: Set<UUID>
    
    private var targetGoals: [Goal] {
        modifiedGoals.filter { targetGoalIds.contains($0.id) }
    }

    var body: some View {
        NavigationView {
            ZStack {
                // 背景グラデーション
                LinearGradient(
                    gradient: Gradient(colors: [Color(hex: "D4E1E8")!.opacity(0.5), Color(hex: "D4E1E8")!]),
                    startPoint: .top,
                    endPoint: .bottom
                ).ignoresSafeArea()

                // ノート風のUI
                ZStack(alignment: .top) {
                    // 白いコンテナ
                VStack(spacing: 0) {
                        Spacer().frame(height: 25) // リングのための余白
                    
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            goalListSection
                            memoSection
                        }
                    }
                    .padding(.top)
                }
                .background(Color.white)
                .cornerRadius(20)
                .shadow(color: .gray.opacity(0.4), radius: 10, y: 5)
                    
                    // リングを上に重ねる
                    binderRings
                        .offset(y: -5) // 少し上にオフセット
                }
                .padding()

            }
            .navigationTitle("目標をまとめて編集")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("キャンセル") {
                        // 変更を元に戻す
                        presentationMode.wrappedValue.dismiss()
                    }
                    .foregroundColor(Color(hex: "2A0800"))
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("保存") {
                        applyMemoToAllGoals()
                        // UserDefaultsに保存
                        saveGoalsToUserDefaults()
                        print("DEBUG: 保存ボタン押下 - modifiedGoals count: \(modifiedGoals.count)")
                        print("DEBUG: 最初の目標のisCompleted: \(modifiedGoals.first?.isCompleted ?? false)")
                        if let firstGoal = modifiedGoals.first {
                            print("DEBUG: 編集対象の目標ID: \(firstGoal.id)")
                        }
                        // 変更されたgoalsをonSaveに渡す
                        onSave(modifiedGoals)
                        presentationMode.wrappedValue.dismiss()
                    }
                    .foregroundColor(Color(hex: "2A0800"))
                    .bold()
                }
            }
            .onAppear(perform: setupInitialState)
        }
    }

    private var binderRings: some View {
        HStack(spacing: 18) {
            ForEach(1..<9) { _ in
                ZStack(alignment: .top) {
                    // 穴（上に寄せる）
                    Rectangle()
                        .fill(Color.gray.opacity(0.8))
                        .frame(width: 18, height: 16)
                        .cornerRadius(2)
                        .offset(y: 12)
                    // 左の縦線
                    Rectangle()
                        .fill(Color.gray.opacity(0.6))
                        .frame(width: 3, height: 40)
                        .offset(x: -4, y: -12)
                    // 右の縦線
                    Rectangle()
                        .fill(Color.gray.opacity(0.6))
                        .frame(width: 3, height: 40)
                        .offset(x: 4, y: -12)
                }
            }
        }
        .frame(height: 40)
        .padding(.top, 8)
    }
    
    private var goalListSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("各目標の達成・未達成")
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(Color(hex: "2A0800")!.opacity(0.7))
                .padding(.horizontal)
                .padding(.bottom, 10)

            ForEach(Array(modifiedGoals.enumerated()), id: \.element.id) { index, goal in
                if targetGoalIds.contains(goal.id) {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 15) {
                            Button(action: {
                                toggleGoalCompletion(for: goal.id)
                            }) {
                                Image(systemName: goal.isCompleted ? "checkmark.square.fill" : "square")
                                    .font(.title2)
                                    .foregroundColor(goal.isCompleted ? .green : Color(hex: "2A0800"))
                            }
                            Text(goal.title)
                                .font(.system(size: 17))
                                .strikethrough(goal.isCompleted, color: .gray)
                                .foregroundColor(Color(hex: "2A0800"))
                            Spacer()
                        }
                        .padding(.horizontal)
                        .padding(.vertical, 8)

                        Divider().padding(.leading, 55)
                    }
                }
            }
        }
    }
    
    private var memoSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("この期間全体のメモ・振り返り")
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(Color(hex: "2A0800")!.opacity(0.7))
                .padding(.top, 20)
            
            TextEditor(text: $commonMemo)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 150)
                .padding(8)
                .background(Color.gray.opacity(0.05))
                .cornerRadius(10)
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(Color.gray.opacity(0.2), lineWidth: 1)
                )
                .foregroundColor(Color(hex: "2A0800"))
                .onChange(of: commonMemo) { newMemo in
                    // メモが変更された時に対象の目標のUserDefaultsに保存
                    for goal in modifiedGoals {
                        if targetGoalIds.contains(goal.id) {
                            let memoKey = "goal_memo_\(goal.id.uuidString)"
                            UserDefaults.standard.set(newMemo, forKey: memoKey)
                        }
                    }
                }
        }
        .padding(.horizontal)
        .padding(.bottom, 20)
    }

        private func setupInitialState() {
        // 元のgoals配列全体をコピーして作業用に使用
        self.modifiedGoals = goals
        print("DEBUG: setupInitialState - modifiedGoals count: \(modifiedGoals.count)")
        print("DEBUG: setupInitialState - targetGoalIds count: \(targetGoalIds.count)")
        for goalId in targetGoalIds {
            print("DEBUG: setupInitialState - targetGoalId: \(goalId)")
        }
        for goal in modifiedGoals {
            print("DEBUG: setupInitialState - goal ID: \(goal.id), isCompleted: \(goal.isCompleted)")
        }
        // 既存のメモが全て同じなら初期値にする
        let targetGoals = goals.filter { targetGoalIds.contains($0.id) }
        let memos = Set(targetGoals.map { $0.memo })
        if memos.count == 1 {
            commonMemo = memos.first ?? ""
        } else {
            // UserDefaultsからメモを読み込む
            let savedMemos = targetGoals.compactMap { goal -> String? in
                let memoKey = "goal_memo_\(goal.id.uuidString)"
                return UserDefaults.standard.string(forKey: memoKey)
            }
            
            if !savedMemos.isEmpty {
                let uniqueMemos = Set(savedMemos)
                if uniqueMemos.count == 1 {
                    commonMemo = uniqueMemos.first ?? ""
                } else {
                    commonMemo = ""
                }
            } else {
                commonMemo = ""
            }
        }
    }

    private func applyMemoToAllGoals() {
        // 対象の目標のみメモを更新
        for i in modifiedGoals.indices {
            if targetGoalIds.contains(modifiedGoals[i].id) {
                modifiedGoals[i].memo = commonMemo
                // UserDefaultsにも保存
                let memoKey = "goal_memo_\(modifiedGoals[i].id.uuidString)"
                UserDefaults.standard.set(commonMemo, forKey: memoKey)
            }
        }
    }
    
    private func saveGoalsToUserDefaults() {
        if let data = try? JSONEncoder().encode(modifiedGoals) {
            UserDefaults.standard.set(data, forKey: "savedGoals")
        }
    }
    
    // チェックボックス変更時の処理を修正
    private func toggleGoalCompletion(for goalId: UUID) {
        if let index = modifiedGoals.firstIndex(where: { $0.id == goalId }) {
            modifiedGoals[index].isCompleted.toggle()
            print("DEBUG: チェックボックス変更 - Goal ID: \(goalId), isCompleted: \(modifiedGoals[index].isCompleted)")
        }
    }
}

struct RoutinePieChartView: View {
    let routine: RoutineTemplate
    let leaderThreshold: Double = 15.0 // 15度未満ならリーダー線
    
    var body: some View {
        GeometryReader { geometry in
            let size = min(geometry.size.width, geometry.size.height)
            let center = CGPoint(x: size/2, y: size/2)
            let radius = size/2 - 8
            ZStack {
                // ベース（24時間グレー）
                Circle()
                    .fill(Color.gray.opacity(0.13))
                // 各タスクをピザ型で描画
                ForEach(Array(routine.tasks.enumerated()), id: \ .element.id) { idx, task in
                    let startAngle = angleFromDate(task.startTime)
                    let endAngle = startAngle + angleFromMinutes(task.duration)
                    
                    // グラデーション色の処理
                    let colorString = task.color
                    let isGradient = colorString.contains("-")
                    
                    if isGradient {
                        // グラデーション色の場合
                        let hexes = colorString.split(separator: "-").map { String($0) }
                        let colors = hexes.compactMap { Color(hex: $0) }
                        if colors.count == 2 {
                            // ピザ型扇形（グラデーション）
                            Path { path in
                                path.move(to: center)
                                path.addArc(center: center, radius: radius, startAngle: .degrees(startAngle-90), endAngle: .degrees(endAngle-90), clockwise: false)
                            }
                            .fill(
                                AngularGradient(
                                    gradient: Gradient(colors: colors),
                                    center: .center,
                                    startAngle: .degrees(startAngle-90),
                                    endAngle: .degrees(endAngle-90)
                                )
                            )
                        } else {
                            // グラデーション解析失敗時は単色
                            Path { path in
                                path.move(to: center)
                                path.addArc(center: center, radius: radius, startAngle: .degrees(startAngle-90), endAngle: .degrees(endAngle-90), clockwise: false)
                            }
                            .fill(Color.blue)
                        }
                    } else {
                        // 単色の場合
                        let color = Color(hex: task.color) ?? .blue
                        Path { path in
                            path.move(to: center)
                            path.addArc(center: center, radius: radius, startAngle: .degrees(startAngle-90), endAngle: .degrees(endAngle-90), clockwise: false)
                        }
                        .fill(color)
                    }
                    // ラベル・リーダー線
                    let midAngle = (startAngle + endAngle) / 2
                    let arcAngle = endAngle - startAngle
                    if arcAngle < leaderThreshold {
                        // リーダー線＋外側ラベル
                        let leaderStart = pointOnCircle(center: size/2, radius: radius*0.85, angle: midAngle)
                        let leaderEnd = pointOnCircle(center: size/2, radius: radius + 32, angle: midAngle)
                        Path { path in
                            path.move(to: leaderStart)
                            path.addLine(to: leaderEnd)
                        }
                        .stroke(Color.gray.opacity(0.5), lineWidth: 1.2)
                        // ラベル（リーダー線のすぐ隣）
                        let isLeft = (midAngle > 90 && midAngle < 270)
                        let labelPos = pointOnCircle(center: size/2, radius: radius + 34, angle: midAngle)
                        Text(task.title)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.primary)
                            .background(Color.white.opacity(0.7))
                            .frame(width: 80, alignment: isLeft ? .trailing : .leading)
                            .multilineTextAlignment(isLeft ? .trailing : .leading)
                            .lineSpacing(0)
                            .lineLimit(2)
                            .minimumScaleFactor(0.8)
                            .allowsTightening(true)
                            .position(labelPos)
                    } else {
                        // 扇形内ラベル
                        let labelPos = pointOnCircle(center: size/2, radius: radius*0.6, angle: midAngle)
                        Text(task.title)
                            .font(.system(size: 8, weight: .bold))
                            .foregroundColor(.white)
                            .shadow(color: .black.opacity(0.18), radius: 1, x: 0, y: 1)
                            .frame(width: 48, height: 48)
                            .multilineTextAlignment(.center)
                            .lineSpacing(-4)
                            .lineLimit(2)
                            .minimumScaleFactor(0.8)
                            .allowsTightening(true)
                            .position(labelPos)
                    }
                    // 開始時刻（円の外側）
                    let startPos = pointOnCircle(center: size/2, radius: radius + 18, angle: startAngle)
                    Text(timeString(date: task.startTime))
                        .font(.system(size: 10, weight: .regular))
                        .foregroundColor(.secondary)
                        .position(startPos)
                    // 終了時刻（円の外側）
                    let endTime = Calendar.current.date(byAdding: .minute, value: task.duration, to: task.startTime) ?? task.startTime
                    let endPos = pointOnCircle(center: size/2, radius: radius + 18, angle: endAngle)
                    Text(timeString(date: endTime))
                        .font(.system(size: 10, weight: .regular))
                        .foregroundColor(.secondary)
                        .position(endPos)
                }
            }
            .frame(width: size, height: size)
        }
    }
    // 開始時刻→角度
    private func angleFromDate(_ date: Date) -> Double {
        let comps = Calendar.current.dateComponents([.hour, .minute], from: date)
        let hour = Double(comps.hour ?? 0)
        let min = Double(comps.minute ?? 0)
        return ((hour * 60 + min) / 1440.0) * 360.0
    }
    // 分数→角度
    private func angleFromMinutes(_ minutes: Int) -> Double {
        return (Double(minutes) / 1440.0) * 360.0
    }
    // 円周上の座標計算
    private func pointOnCircle(center: CGFloat, radius: CGFloat, angle: Double) -> CGPoint {
        let rad = (angle - 90) * Double.pi / 180
        return CGPoint(x: center + CGFloat(cos(rad)) * radius, y: center + CGFloat(sin(rad)) * radius)
    }
    private func timeString(date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ja_JP")
        f.dateFormat = "H:mm"
        return f.string(from: date)
    }
}

// 追加: 現在の目標トップ画面
struct CurrentGoalsView: View {
    @Binding var goals: [Goal]
    @Binding var goalCategories: [GoalCategory]
    @Binding var allSchedules: [Date: [Schedule]]
    var onSelectCategory: (GoalCategory) -> Void
    var goalsUpdateTrigger: Int  // 強制更新用
    @Binding var selectedCategory: GoalCategory?  // 外部から受け取る
    @State private var selectedPeriod: Goal.Period = .allTime
    @State private var customDays: Int = 10
    @State private var inlineEditingGoalId: UUID? = nil
    @State private var inlineEditingTitle: String = ""
    @FocusState private var isInlineTitleFocused: Bool
    @State private var showAddSheet = false
    @State private var showCategoryChangeSheet = false
    @State private var goalToChangeCategory: Goal? = nil
    @State private var showRewardEditSheet = false
    @State private var goalToEditReward: Goal? = nil

    private var filteredGoals: [Goal] {
        let today = Calendar.current.startOfDay(for: Date())
        let futureGoals = goals.filter { !$0.isHidden && $0.endDate >= today }
        switch selectedPeriod {
        case .allTime:
            return futureGoals
        case .weekly:
            return futureGoals.filter { goal in
                if let expectedEnd = Calendar.current.date(byAdding: .day, value: 7, to: Calendar.current.startOfDay(for: goal.startDate)) {
                    return Calendar.current.isDate(goal.endDate, inSameDayAs: expectedEnd)
                }
                return false
            }
        case .monthly:
            return futureGoals.filter { goal in
                if let expectedEnd = Calendar.current.date(byAdding: .month, value: 1, to: Calendar.current.startOfDay(for: goal.startDate)) {
                    return Calendar.current.isDate(goal.endDate, inSameDayAs: expectedEnd)
                }
                return false
            }
        case .quarterly:
            return futureGoals.filter { goal in
                if let expectedEnd = Calendar.current.date(byAdding: .month, value: 3, to: Calendar.current.startOfDay(for: goal.startDate)) {
                    return Calendar.current.isDate(goal.endDate, inSameDayAs: expectedEnd)
                }
                return false
            }
        case .yearly:
            return futureGoals.filter { goal in
                if let expectedEnd = Calendar.current.date(byAdding: .year, value: 1, to: Calendar.current.startOfDay(for: goal.startDate)) {
                    return Calendar.current.isDate(goal.endDate, inSameDayAs: expectedEnd)
                }
                return false
            }
        case .custom:
            return futureGoals.filter { goal in
                let start = Calendar.current.startOfDay(for: goal.startDate)
                let end = Calendar.current.startOfDay(for: goal.endDate)
                let diff = Calendar.current.dateComponents([.day], from: start, to: end).day ?? 0
                return diff == customDays
            }
        }
    }
    
    var body: some View {
        ZStack {
            Color(hex: "D4E1E8")!.ignoresSafeArea()
            Group {
                if let selected = selectedCategory {
                    AnyView(GoalTabView(goals: $goals, category: selected, goalCategories: $goalCategories, allSchedules: $allSchedules, onBack: { selectedCategory = nil }))
                } else {
                    AnyView(
                    VStack(spacing: 0) {
                        Text("現在の目標")
                            .font(.system(size: 28, weight: .bold))
                            .foregroundColor(Color(hex: "2A0800"))
                            .padding(.top, 24)
                        Picker("期間", selection: $selectedPeriod) {
                            ForEach(Goal.Period.allCases, id: \.self) { period in
                                Text(period.rawValue).tag(period)
                            }
                        }
                        .pickerStyle(SegmentedPickerStyle())
                        .padding(.horizontal)
                        if selectedPeriod == .custom {
                            HStack {
                                Text("期間を指定")
                                    .font(.subheadline)
                                TextField("日数", value: $customDays, formatter: NumberFormatter())
                                    .keyboardType(.numberPad)
                                    .frame(width: 60)
                                    .textFieldStyle(RoundedBorderTextFieldStyle())
                                Text("日間")
                            }
                            .padding(.horizontal)
                            .padding(.bottom, 4)
                        }
                        Spacer().frame(height: 16)
                        if filteredGoals.isEmpty {
                            Spacer()
                            VStack(alignment: .leading, spacing: 16) {
                                Text("使い方")
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundColor(Color(hex: "2A0800"))
                                
                                Text("「目標を追加」をタップ→達成したい目標を入力→何日以内に達成するのかを決める")
                                    .font(.system(size: 14))
                                    .foregroundColor((Color(hex: "2A0800") ?? .black).opacity(0.8))
                                    .multilineTextAlignment(.leading)
                                
                                Text("主要機能")
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundColor(Color(hex: "2A0800"))
                                    .padding(.top, 8)
                                
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("🗂️カテゴリー別目標管理")
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(Color(hex: "2A0800"))
                                    Text("仕事、趣味、恋愛、健康など、生活の各分野で目標を設定。新しいカテゴリーも自由に追加可能。")
                                        .font(.system(size: 12))
                                        .foregroundColor((Color(hex: "2A0800") ?? .black).opacity(0.7))
                                        .multilineTextAlignment(.leading)
                                    
                                    Text("📅 期間設定機能")
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(Color(hex: "2A0800"))
                                    Text("1週間、1ヶ月間、3ヶ月、年間、カスタム期間から選択。あなたのペースに合わせた目標設定が可能。")
                                        .font(.system(size: 12))
                                        .foregroundColor((Color(hex: "2A0800") ?? .black).opacity(0.7))
                                        .multilineTextAlignment(.leading)
                                    
                                    Text("🍰ご褒美機能")
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(Color(hex: "2A0800"))
                                    Text("目標達成時に自分へのご褒美を事前に設定。達成感と楽しみを両立して、継続的な努力をサポート。")
                                        .font(.system(size: 12))
                                        .foregroundColor((Color(hex: "2A0800") ?? .black).opacity(0.7))
                                        .multilineTextAlignment(.leading)
                                    
                                    Text("🧗進捗管理")
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(Color(hex: "2A0800"))
                                    Text("目標の達成状況を一目で確認。進捗率でモチベを維持し、完了した目標の履歴も記録。")
                                        .font(.system(size: 12))
                                        .foregroundColor((Color(hex: "2A0800") ?? .black).opacity(0.7))
                                        .multilineTextAlignment(.leading)
                                }
                            }
                            .padding(.horizontal, 24)
                            .padding(.vertical, 20)
                            .background(Color.white.opacity(0.8))
                            .cornerRadius(16)
                            .padding(.horizontal, 16)
                            Spacer()
                        } else {
                            List {
                                ForEach(filteredGoals) { goal in
                                    HStack {
                                        VStack(alignment: .center, spacing: 4) {
                                            Button(action: {
                                                if let idx = goals.firstIndex(where: { $0.id == goal.id }) {
                                            goals[idx].isCompleted.toggle()
                                        }
                                    }) {
                                        Image(systemName: goal.isCompleted ? "checkmark.square.fill" : "square")
                                            .foregroundColor(goal.isCompleted ? .green : Color(hex: "2A0800")!)
                                    }
                                    .buttonStyle(PlainButtonStyle())
                                    
                                    if goal.isCompleted {
                                        Text("目標達成！")
                                            .font(.caption2)
                                            .foregroundColor(.green)
                                            .fontWeight(.medium)
                                    }
                                }
                                .frame(width: 50)
                                
                                VStack(alignment: .leading, spacing: 4) {
                                    if inlineEditingGoalId == goal.id {
                                        TextField("タイトル", text: Binding(
                                            get: { inlineEditingTitle },
                                            set: { inlineEditingTitle = $0 }
                                        ))
                                        .font(.system(size: 18, weight: .bold))
                                        .textFieldStyle(.roundedBorder)
                                        .focused($isInlineTitleFocused)
                                        .onSubmit { commitInlineEdit(for: goal) }
                                        .submitLabel(.done)
                                        .onAppear {
                                            inlineEditingTitle = goal.title
                                            DispatchQueue.main.async { isInlineTitleFocused = true }
                                        }
                                        .onChange(of: isInlineTitleFocused) { focused in
                                            if !focused && inlineEditingGoalId == goal.id {
                                                commitInlineEdit(for: goal)
                                            }
                                        }
                                    } else {
                                    Text(goal.title)
                                        .font(.system(size: 18, weight: .bold))
                                        .foregroundColor(Color(hex: "2A0800")!)
                                    }
                                    
                                    Text("期限: \(shortDateString(date: goal.endDate))")
                                        .font(.caption)
                                        .foregroundColor(.gray)
                                    
                                    // ご褒美とポイント目標の表示
                                    if let reward = goal.reward {
                                        VStack(alignment: .leading, spacing: 2) {
                                            // ご褒美の説明
                                            HStack {
                                                Image(systemName: "gift.fill")
                                                    .font(.caption)
                                                    .foregroundColor(.orange)
                                                Text(reward.description)
                                                    .font(.caption)
                                                    .foregroundColor(Color(hex: "2A0800")!)
                                            }
                                            .onTapGesture {
                                                print("DEBUG: ご褒美タップ - goal.title: \(goal.title)")
                                                print("DEBUG: ご褒美タップ - goal.reward: \(goal.reward?.description ?? "nil")")
                                                goalToEditReward = goal
                                                print("DEBUG: ご褒美タップ後 - goalToEditReward: \(goalToEditReward?.title ?? "nil")")
                                            }
                                            
                                            // ポイント目標とタスクテンプレート
                                            if !reward.taskTemplates.isEmpty {
                                                let totalPoints = reward.taskTemplates.reduce(0) { $0 + $1.pointsToEarn }
                                                let currentPointsRaw = calculateCurrentPoints(for: goal, templates: reward.taskTemplates)
                                                let currentPoints = Double(currentPointsRaw) / 2.0  // 内部値を0.5で割って表示
                                                
                                                HStack {
                                                    Image(systemName: "star.fill")
                                                        .font(.caption)
                                                        .foregroundColor(.yellow)
                                                    Text("\(String(format: "%.1f", currentPoints))/\(totalPoints)ポイント")
                                                        .font(.caption)
                                                        .foregroundColor(Color(hex: "2A0800")!)
                                                }
                                                
                                                // タスクテンプレート名の表示
                                                VStack(alignment: .leading, spacing: 1) {
                                                    ForEach(reward.taskTemplates, id: \.id) { template in
                                                        let templateCurrentPointsRaw = calculateTemplatePoints(for: goal, template: template)
                                                        let templateCurrentPoints = Double(templateCurrentPointsRaw) / 2.0  // 内部値を0.5で割って表示
                                                        HStack {
                                                            Text("• \(template.templateTitle)")
                                                                .font(.caption2)
                                                                .foregroundColor(Color(hex: "2A0800")!.opacity(0.8))
                                                            Text("\(String(format: "%.1f", templateCurrentPoints))/\(template.pointsToEarn)")
                                                                .font(.caption2)
                                                                .foregroundColor(Color(hex: "2A0800")!.opacity(0.8))
                                                        }
                                                    }
                                                }
                                                .padding(.top, 1)
                                            }
                                        }
                                        .padding(.top, 2)
                                    }
                                }
                                .onLongPressGesture {
                                    inlineEditingGoalId = goal.id
                                }
                                
                                HStack {
                                Spacer()
                                    Text(goal.categoryName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "未分類" : goal.categoryName)
                                        .font(.caption)
                                        .padding(6)
                                        .background(Color(hex: "D4E1E8")!.opacity(0.5))
                                        .cornerRadius(8)
                                }
                                .onTapGesture {
                                    print("DEBUG: カテゴリータップ検知: \(goal.categoryName)")
                                    onSelectCategory(GoalCategory(name: goal.categoryName))
                                }
                                .onLongPressGesture {
                                    goalToChangeCategory = goal
                                    showCategoryChangeSheet = true
                                }
                            }
                            .padding(.vertical, 6)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    if let idx = goals.firstIndex(where: { $0.id == goal.id }) {
                                        goals.remove(at: idx)
                                    }
                                } label: {
                                    Label("削除", systemImage: "trash")
                                }
                            }
                            .listRowBackground(Color.white.opacity(0.5))
                        }
                    }
                    .scrollContentBackground(.hidden)
                    .listStyle(PlainListStyle())
                }
                // 下部に追加ボタン
                HStack {
                    Spacer(minLength: 16)
                    Button(action: { showAddSheet = true }) {
                        HStack {
                            Image(systemName: "plus.circle.fill")
                                .font(.title)
                            Text("目標を追加")
                                .font(.system(size: 18, weight: .bold))
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color(hex: "2A0800")!)
                        .cornerRadius(16)
                    }
                    Spacer(minLength: 16)
                }
                .padding(.bottom, 24)
                .padding(.top, 8)
            }
                    )
                }
            }
        }
        .overlay(
            Group {
                if showAddSheet {
                    ZStack {
                        // 目標追加シート（画面全体）
            GoalAddSheet(category: GoalCategory(name: "未分類"), goalCategories: goalCategories, onSave: { newGoals in
                goals.append(contentsOf: newGoals)
                showAddSheet = false
            }, onAddCategory: { newCategory in
                if !goalCategories.contains(where: { $0.name == newCategory.name }) {
                    var categoryToAdd = newCategory
                    categoryToAdd.isHidden = false
                    goalCategories.append(categoryToAdd)
                }
                        }, onCancel: {
                            showAddSheet = false
                        })
                        .ignoresSafeArea(.all, edges: .bottom) // 下部のタブバー以外は無視
                        .background(Color(hex: "D4E1E8")!) // 背景色を統一
                        
                        // タブバーエリアを最前面に表示
                        VStack {
                            Spacer()
                            Rectangle()
                                .fill(Color.clear)
                                .frame(height: 100) // タブバーの高さ
                                .allowsHitTesting(false) // タップイベントを無効化
                        }
                    }
                }
            }
        )
        .sheet(isPresented: $showCategoryChangeSheet) {
            CategoryChangeSheet(
                goal: goalToChangeCategory,
                goalCategories: goalCategories,
                onSave: { newCategoryName in
                    if let goal = goalToChangeCategory,
                       let idx = goals.firstIndex(where: { $0.id == goal.id }) {
                        goals[idx].categoryName = newCategoryName
                    }
                    showCategoryChangeSheet = false
                    goalToChangeCategory = nil
                },
                onCancel: {
                    showCategoryChangeSheet = false
                    goalToChangeCategory = nil
                }
            )
        }
        .sheet(item: $goalToEditReward) { goal in
            RewardEditSheet(
                goal: goal,
                onSave: { updatedGoal in
                    if let idx = goals.firstIndex(where: { $0.id == goal.id }) {
                        goals[idx] = updatedGoal
                    }
                    goalToEditReward = nil
                },
                onCancel: {
                    goalToEditReward = nil
                }
            )
        }
        .onAppear {
            print("DEBUG: CurrentGoalsView - onAppear実行")
        }
        .onChange(of: goals) { _ in
            print("DEBUG: CurrentGoalsView - goals変更検知")
            print("DEBUG: CurrentGoalsView - goals count: \(goals.count)")
            if let firstGoal = goals.first {
                print("DEBUG: CurrentGoalsView - goalsの最初の目標ID: \(firstGoal.id), isCompleted: \(firstGoal.isCompleted)")
            }
        }
        .onChange(of: goalsUpdateTrigger) { _ in
            print("DEBUG: CurrentGoalsView - goalsUpdateTrigger変更検知")
            print("DEBUG: CurrentGoalsView - goals count: \(goals.count)")
            if let firstGoal = goals.first {
                print("DEBUG: CurrentGoalsView - goalsの最初の目標ID: \(firstGoal.id), isCompleted: \(firstGoal.isCompleted)")
            }
        }
    }
    
    func commitInlineEdit(for goal: Goal) {
        let trimmed = inlineEditingTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty, let idx = goals.firstIndex(where: { $0.id == goal.id }) {
            goals[idx].title = trimmed
        }
        inlineEditingGoalId = nil
        isInlineTitleFocused = false
    }
    func shortDateString(date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ja_JP")
        formatter.dateFormat = "yy年M月d日"
        return formatter.string(from: date)
    }
    
    // 目標の現在のポイントを計算
    private func calculateCurrentPoints(for goal: Goal, templates: [RewardTaskTemplate]) -> Int {
        let calendar = Calendar.current
        let startDate = calendar.startOfDay(for: goal.startDate)
        let endDate = calendar.startOfDay(for: goal.endDate)
        
        var totalPoints = 0
        
        print("🔍 [CurrentGoalsView] ポイント計算開始: \(goal.title)")
        print("📅 期間: \(startDate) - \(endDate)")
        print("📋 テンプレート数: \(templates.count)")
        
        for template in templates {
            let points = calculateTemplatePoints(for: goal, template: template)
            totalPoints += points
            print("📝 テンプレート: \(template.templateTitle) -> \(points)ポイント")
        }
        
        print("✅ 総ポイント: \(totalPoints)")
        return totalPoints
    }
    
    // 特定のテンプレートの現在のポイントを計算
    private func calculateTemplatePoints(for goal: Goal, template: RewardTaskTemplate) -> Int {
        let calendar = Calendar.current
        let startDate = calendar.startOfDay(for: goal.startDate)
        let endDate = calendar.startOfDay(for: goal.endDate)
        
        var points = 0
        
        print("🔍 [CurrentGoalsView] テンプレートポイント計算: \(template.templateTitle)")
        print("📅 期間: \(startDate) - \(endDate)")
        print("📊 allSchedules件数: \(allSchedules.count)")
        
        // 目標期間内のスケジュールを検索
        for (date, schedules) in allSchedules {
            if date >= startDate && date <= endDate {
                print("📅 対象日付: \(date), スケジュール数: \(schedules.count)")
                for schedule in schedules {
                    // テンプレートのタイトルと一致するスケジュールを探す
                    if schedule.title == template.templateTitle {
                        print("🎯 マッチングスケジュール: \(schedule.title), ステータス: \(schedule.status?.rawValue ?? "nil")")
                        // スケジュールのステータスに基づいてポイントを計算
                        // 1回のスケジュール完了で1ポイント、遅延で0.5ポイント
                        switch schedule.status {
                        case .completed:
                            points += 1
                            print("✅ 完了: +1ポイント")
                        case .delayed:
                            points += 1  // 遅延でも1ポイント（0.5ポイントは小数点になるため整数で計算）
                            print("⏰ 遅延: +1ポイント")
                        case .failed, .notStarted, .none:
                            print("❌ 未完了: +0ポイント")
                            break
                        }
                    }
                }
            }
        }
        
        print("📊 テンプレート \(template.templateTitle) の総ポイント: \(points)")
        return points
    }
}

struct TaskListView: View {
    let date: Date
    let schedules: [Schedule]
    let onSave: ([Schedule]) -> Void
    @Environment(\.presentationMode) var presentationMode
    @State private var scheduleStates: [UUID: TaskStatus?] = [:]
    
    private var sortedSchedules: [Schedule] {
        schedules.sorted { schedule1, schedule2 in
            let calendar = Calendar.current
            let components1 = calendar.dateComponents([.hour, .minute], from: schedule1.time)
            let components2 = calendar.dateComponents([.hour, .minute], from: schedule2.time)
            
            let time1 = (components1.hour ?? 0) * 60 + (components1.minute ?? 0)
            let time2 = (components2.hour ?? 0) * 60 + (components2.minute ?? 0)
            
            return time1 < time2
        }
    }
    
    private func timeString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }
    
    private func endTimeString(for schedule: Schedule) -> String {
        let endTime = Calendar.current.date(byAdding: .minute, value: schedule.duration, to: schedule.time) ?? schedule.time
        return timeString(endTime)
    }
    
    private func colorForSchedule(_ schedule: Schedule) -> Color {
        let colorString = schedule.color
        if colorString.contains("-") {
            // グラデーション色の場合
            let hexes = colorString.split(separator: "-").map { String($0) }
            let colors = hexes.compactMap { Color(hex: $0) }
            if colors.count == 2 {
                return colors[0] // グラデーションの最初の色を使用
            }
        }
        return Color(hex: colorString) ?? .blue
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                Color(hex: "D4E1E8")!.ignoresSafeArea()
                VStack(spacing: 0) {
                    if sortedSchedules.isEmpty {
                        Spacer()
                        Text("この日の予定はありません")
                            .foregroundColor(.gray)
                            .font(.system(size: 18))
                        Spacer()
                    } else {
                        List {
                            ForEach(sortedSchedules) { schedule in
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack(spacing: 12) {
                                        // 色付きドット
                                        if schedule.color.contains("-") {
                                            // グラデーション色の場合
                                            HStack(spacing: 2) {
                                                let hexes = schedule.color.split(separator: "-").map { String($0) }
                                                let colors = hexes.compactMap { Color(hex: $0) }
                                                if colors.count == 2 {
                                                    Circle()
                                                        .fill(colors[0])
                                                        .frame(width: 8, height: 8)
                                                    Circle()
                                                        .fill(colors[1])
                                                        .frame(width: 8, height: 8)
                                                } else {
                                                    Circle()
                                                        .fill(Color.blue)
                                                        .frame(width: 12, height: 12)
                                                }
                                            }
                                        } else {
                                            // 単色の場合
                                            Circle()
                                                .fill(colorForSchedule(schedule))
                                                .frame(width: 12, height: 12)
                                        }
                                        
                                        // 時間範囲
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text("\(timeString(schedule.time)) ~ \(endTimeString(for: schedule))")
                                                .font(.system(size: 14, weight: .medium))
                                                .foregroundColor(Color(hex: "2A0800"))
                                        }
                                        .frame(width: 80, alignment: .leading)
                                        
                                        // タスク名
                                        Text(schedule.title)
                                            .font(.system(size: 16))
                                            .foregroundColor(Color(hex: "2A0800"))
                                            .lineLimit(2)
                                            .multilineTextAlignment(.leading)
                                        
                                        Spacer()
                                    }
                                    
                                    // 実行状態セグメント
                                    Picker("実行状態", selection: Binding(
                                        get: { scheduleStates[schedule.id] ?? schedule.status },
                                        set: { newValue in
                                            scheduleStates[schedule.id] = newValue
                                        }
                                    )) {
                                        Text("未選択").tag(TaskStatus?.none)
                                        ForEach(TaskStatus.allCases) { status in
                                            Text(status.rawValue).tag(Optional(status))
                                        }
                                    }
                                    .pickerStyle(.segmented)
                                    .scaleEffect(0.9)
                                }
                                .padding(.vertical, 8)
                                .listRowBackground(Color.white.opacity(0.5))
                            }
                        }
                        .listStyle(PlainListStyle())
                        .scrollContentBackground(.hidden)
                    }
                }
            }
            .navigationTitle("\(dayString(date))の予定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("保存") {
                        saveScheduleStates()
                        presentationMode.wrappedValue.dismiss()
                    }
                    .foregroundColor(Color(hex: "2A0800"))
                    .fontWeight(.bold)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("閉じる") {
                        presentationMode.wrappedValue.dismiss()
                    }
                    .foregroundColor(Color(hex: "2A0800"))
                }
            }
        }
    }
    
    private func dayString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ja_JP")
        formatter.dateFormat = "M月d日"
        return formatter.string(from: date)
    }
    
    private func saveScheduleStates() {
        var updatedSchedules = schedules
        for (scheduleId, newStatus) in scheduleStates {
            if let index = updatedSchedules.firstIndex(where: { $0.id == scheduleId }) {
                updatedSchedules[index].status = newStatus
                updatedSchedules[index].pointsEarned = newStatus?.points ?? 0
            }
        }
        onSave(updatedSchedules)
    }
}

// Setのunique拡張
extension Array where Element: Hashable {
    func uniqued() -> [Element] {
        Array(Set(self))
    }
}

#Preview {
    ContentView()
}

// 設定画面
struct SettingsView: View {
    @Environment(\.dismiss) var dismiss
    @State private var selectedTiming: NotificationTiming = {
        let raw = UserDefaults.standard.string(forKey: "notificationTiming") ?? NotificationTiming.atTime.rawValue
        return NotificationTiming(rawValue: raw) ?? .atTime
    }()
    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("通知タイミング")) {
                    Picker("通知タイミング", selection: $selectedTiming) {
                        ForEach(NotificationTiming.allCases) { t in
                            Text(t.title).tag(t)
                        }
                    }
                    .pickerStyle(.inline)
                }
            }
            .navigationTitle("設定")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("閉じる") { dismiss() }
                }
            }
        }
        .onChange(of: selectedTiming) { newValue in
            UserDefaults.standard.set(newValue.rawValue, forKey: "notificationTiming")
        }
    }
}

// 今週のToDo画面
struct WeeklyTodoView: View {
    @StateObject private var todoManager = WeeklyTodoManager.shared
    @State private var newTodoTitle = ""
    @State private var showAddTodo = false
    @State private var showWeekSettings = false
    @State private var selectedDate = Date()
    @Binding var allSchedules: [Date: [Schedule]]
    @Environment(\.dismiss) var dismiss
    
    private var weekRangeText: String {
        let weekRange = todoManager.getCurrentWeekRange()
        let formatter = DateFormatter()
        formatter.dateFormat = "M月d日"
        return "\(formatter.string(from: weekRange.start)) 〜 \(formatter.string(from: weekRange.end))"
    }
    
    var body: some View {
        ZStack {
            Color(hex: "D4E1E8")!.ignoresSafeArea()
            
            VStack(spacing: 0) {
                // ヘッダー
                HStack {
                    Button(action: {
                        dismiss()
                    }) {
                        Image(systemName: "chevron.left")
                            .font(.title2)
                            .foregroundColor(Color(hex: "2A0800")!)
                    }
                    
                    Text("今週のToDo")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundColor(Color(hex: "2A0800")!)
                    
                    Spacer()
                    
                    HStack(spacing: 16) {
                        Button(action: { showWeekSettings = true }) {
                            Image(systemName: "gear")
                                .font(.title2)
                                .foregroundColor(Color(hex: "2A0800")!)
                        }
                        Button(action: { showAddTodo = true }) {
                            Image(systemName: "plus.circle.fill")
                                .font(.title2)
                                .foregroundColor(Color(hex: "2A0800")!)
                        }
                    }
                }
                .padding()
                .background(Color.white)
                .shadow(color: .black.opacity(0.1), radius: 2, y: 1)

                ScrollView {
                    VStack(spacing: 20) {
                        // 今週の範囲表示
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("今週の期間")
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundColor(Color(hex: "2A0800")!)
                                Spacer()
                            }
                            
                            Text(weekRangeText)
                                .font(.system(size: 14))
                                .foregroundColor(.gray)
                        }
                        .padding()
                        .background(Color.white)
                        .cornerRadius(18)
                        .shadow(color: .black.opacity(0.08), radius: 4, x: 0, y: 2)
                        
                        // Top3セクション
                        if !todoManager.getTop3Todos().isEmpty {
                            VStack(alignment: .leading, spacing: 12) {
                                HStack {
                                    Text("最重要タスク Top3")
                                        .font(.system(size: 20, weight: .bold))
                                        .foregroundColor(Color(hex: "2A0800")!)
                                    Spacer()
                                }
                                
                                ForEach(todoManager.getTop3Todos()) { todo in
                                    Top3TodoRow(todo: todo, todoManager: todoManager)
                                }
                            }
                            .padding()
                            .background(Color.white)
                            .cornerRadius(18)
                            .shadow(color: .black.opacity(0.08), radius: 4, x: 0, y: 2)
                        }
                        
                        // 通常のToDoセクション
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text("今週のToDo")
                                    .font(.system(size: 20, weight: .bold))
                                    .foregroundColor(Color(hex: "2A0800")!)
                                Spacer()
                            }
                            
                            if todoManager.getRegularTodos().isEmpty {
                                Text("ToDoを追加してください")
                                    .foregroundColor(.gray)
                                    .padding()
                            } else {
                                ForEach(todoManager.getRegularTodos()) { todo in
                                    RegularTodoRow(todo: todo, todoManager: todoManager)
                                }
                            }
                        }
                        .padding()
                        .background(Color.white)
                        .cornerRadius(18)
                        .shadow(color: .black.opacity(0.08), radius: 4, x: 0, y: 2)
                    }
                    .padding()
                }
            }
        }
        .navigationBarHidden(true)
        .sheet(isPresented: $showAddTodo) {
            AddTodoSheet(todoManager: todoManager)
        }
        .sheet(isPresented: $showWeekSettings) {
            WeekSettingsSheet(todoManager: todoManager)
        }
    }
}

// Top3 ToDo行
struct Top3TodoRow: View {
    let todo: WeeklyTodo
    let todoManager: WeeklyTodoManager
    
    var body: some View {
        HStack {
            Button(action: { todoManager.toggleTodo(todo) }) {
                Image(systemName: todo.isCompleted ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(todo.isCompleted ? .green : .gray)
                    .font(.title3)
            }
            
            VStack(alignment: .leading, spacing: 4) {
                Text(todo.title)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(todo.isCompleted ? .gray : Color(hex: "2A0800")!)
                    .strikethrough(todo.isCompleted)
                
                Text("\(todo.duration)分")
                    .font(.system(size: 14))
                    .foregroundColor(.gray)
            }
            
            Spacer()
            
            HStack(spacing: 8) {
                Text("\(todo.priority)")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 20, height: 20)
                    .background(Color.orange)
                    .clipShape(Circle())
                
                Button(action: { todoManager.removeTop3(todo) }) {
                    Image(systemName: "xmark.circle")
                        .foregroundColor(.red)
                        .font(.system(size: 16))
                }
            }
        }
        .padding(.vertical, 4)
    }
}

// 通常のToDo行
struct RegularTodoRow: View {
    let todo: WeeklyTodo
    let todoManager: WeeklyTodoManager
    @State private var showTop3Sheet = false
    
    var body: some View {
        HStack {
            Button(action: { todoManager.toggleTodo(todo) }) {
                Image(systemName: todo.isCompleted ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(todo.isCompleted ? .green : .gray)
                    .font(.title3)
            }
            
            VStack(alignment: .leading, spacing: 4) {
                Text(todo.title)
                    .font(.system(size: 16))
                    .foregroundColor(todo.isCompleted ? .gray : Color(hex: "2A0800")!)
                    .strikethrough(todo.isCompleted)
                
                Text("\(todo.duration)分")
                    .font(.system(size: 14))
                    .foregroundColor(.gray)
            }
            
            Spacer()
            
            HStack(spacing: 8) {
                Button(action: { showTop3Sheet = true }) {
                    Image(systemName: "star")
                        .foregroundColor(.orange)
                        .font(.system(size: 16))
                }
                
                Button(action: { todoManager.deleteTodo(todo) }) {
                    Image(systemName: "trash")
                        .foregroundColor(.red)
                        .font(.system(size: 16))
                }
            }
        }
        .padding(.vertical, 4)
        .sheet(isPresented: $showTop3Sheet) {
            Top3SelectionSheet(todo: todo, todoManager: todoManager)
        }
    }
}

// ToDo追加シート
struct AddTodoSheet: View {
    @ObservedObject var todoManager: WeeklyTodoManager
    @State private var newTodoTitle = ""
    @State private var duration = 30
    @State private var showPastTodos = false
    @Environment(\.dismiss) var dismiss
    
    var body: some View {
        NavigationView {
            ZStack {
                Color(hex: "D4E1E8")!.ignoresSafeArea()
                
                VStack(spacing: 20) {
                    Text("新しいToDoを追加")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(Color(hex: "2A0800")!)
                        .padding(.top, 20)
                    
                    VStack(alignment: .leading, spacing: 12) {
                        Text("タイトル")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(Color(hex: "2A0800")!)
                        
                        TextField("ToDoのタイトル", text: $newTodoTitle)
                            .textFieldStyle(RoundedBorderTextFieldStyle())
                    }
                    .padding(.horizontal)
                    
                    VStack(alignment: .leading, spacing: 12) {
                        Text("所要時間")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(Color(hex: "2A0800")!)
                        
                        HStack {
                            Text("所要時間:")
                                .font(.custom("Poppins-Medium", size: 16))
                                .foregroundColor(Color(hex: "2A0800"))
                            Spacer()
                            DatePicker("", selection: Binding(
                                get: {
                                    let calendar = Calendar.current
                                    let components = DateComponents(hour: duration / 60, minute: duration % 60)
                                    return calendar.date(from: components) ?? Date()
                                },
                                set: { newDate in
                                    let calendar = Calendar.current
                                    let hour = calendar.component(.hour, from: newDate)
                                    let minute = calendar.component(.minute, from: newDate)
                                    duration = hour * 60 + minute
                                }
                            ), displayedComponents: .hourAndMinute)
                            .labelsHidden()
                            .accentColor(Color(hex: "2A0800"))
                        }
                        .padding()
                        .background(Color.white)
                        .cornerRadius(10)
                    }
                    .padding(.horizontal)
                    
                    // 過去のTodoから選択ボタン
                    if !todoManager.getPastTodos().isEmpty {
                        Button(action: { showPastTodos = true }) {
                            HStack {
                                Image(systemName: "clock.arrow.circlepath")
                                Text("過去のTodoから選択")
                            }
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.blue)
                            .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.white)
                        .cornerRadius(10)
                    }
                    .padding(.horizontal)
                    }
                    
                    Button(action: {
                        if !newTodoTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            todoManager.addTodo(newTodoTitle.trimmingCharacters(in: .whitespacesAndNewlines), duration: duration)
                            dismiss()
                        }
                    }) {
                        Text("追加")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(newTodoTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? Color.gray : Color.blue)
                            .cornerRadius(10)
                    }
                    .disabled(newTodoTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .padding(.horizontal)
                    
                    Spacer()
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("キャンセル") {
                        dismiss()
                    }
                }
            }
        }
        .sheet(isPresented: $showPastTodos) {
            PastTodoSelectionSheet(todoManager: todoManager, onSelect: { pastTodo in
                newTodoTitle = pastTodo.title
                duration = pastTodo.duration
                showPastTodos = false
            })
        }
    }
}

// 過去のTodo選択シート
struct PastTodoSelectionSheet: View {
    @ObservedObject var todoManager: WeeklyTodoManager
    let onSelect: (WeeklyTodo) -> Void
    @Environment(\.dismiss) var dismiss
    
    var body: some View {
        NavigationView {
            ZStack {
                Color(hex: "D4E1E8")!.ignoresSafeArea()
                
                VStack(spacing: 0) {
                    // ヘッダー
                    HStack {
                        Text("過去のTodoから選択")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundColor(Color(hex: "2A0800")!)
                        Spacer()
                    }
                    .padding()
                    .background(Color.white)
                    .shadow(color: .black.opacity(0.1), radius: 2, y: 1)
                    
                    ScrollView {
                        VStack(spacing: 16) {
                            if todoManager.getPastTodos().isEmpty {
                                VStack(spacing: 12) {
                                    Image(systemName: "clock.arrow.circlepath")
                                        .font(.system(size: 48))
                                        .foregroundColor(.gray)
                                    Text("過去のTodoがありません")
                                        .font(.system(size: 18, weight: .medium))
                                        .foregroundColor(.gray)
                                }
                                .padding(.top, 60)
                            } else {
                                ForEach(todoManager.getPastTodos()) { todo in
                                    PastTodoRow(todo: todo, onSelect: onSelect)
                                }
                            }
                        }
                        .padding()
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("キャンセル") {
                        dismiss()
                    }
                }
            }
        }
    }
}

// 過去のTodo行
struct PastTodoRow: View {
    let todo: WeeklyTodo
    let onSelect: (WeeklyTodo) -> Void
    
    var body: some View {
        Button(action: { onSelect(todo) }) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(todo.title)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(Color(hex: "2A0800")!)
                        .multilineTextAlignment(.leading)
                    
                    HStack {
                        Text("\(todo.duration)分")
                            .font(.system(size: 14))
                            .foregroundColor(.gray)
                        
                        Spacer()
                        
                        Text(formatDate(todo.createdAt))
                            .font(.system(size: 12))
                            .foregroundColor(.gray)
                    }
                }
                
                Spacer()
                
                Image(systemName: "chevron.right")
                    .font(.system(size: 14))
                    .foregroundColor(.gray)
            }
            .padding()
            .background(Color.white)
            .cornerRadius(12)
            .shadow(color: .black.opacity(0.05), radius: 2, x: 0, y: 1)
        }
        .buttonStyle(PlainButtonStyle())
    }
    
    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "M月d日"
        return formatter.string(from: date)
    }
}

// ToDoから予定作成シート
struct ScheduleFromTodoSheet: View {
    let todo: WeeklyTodo
    @Binding var allSchedules: [Date: [Schedule]]
    @State private var selectedDate = Date()
    @State private var selectedTime = Date()
    @State private var duration = 30
    @Environment(\.dismiss) var dismiss
    
    var body: some View {
        NavigationView {
            ZStack {
                Color(hex: "D4E1E8")!.ignoresSafeArea()
                
                VStack(spacing: 20) {
                    Text("予定に追加")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(Color(hex: "2A0800")!)
                        .padding(.top, 20)
                    
                    VStack(alignment: .leading, spacing: 12) {
                        Text("ToDo: \(todo.title)")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(Color(hex: "2A0800")!)
                        
                        DatePicker("日付", selection: $selectedDate, displayedComponents: .date)
                            .datePickerStyle(CompactDatePickerStyle())
                        
                        DatePicker("時間", selection: $selectedTime, displayedComponents: .hourAndMinute)
                            .datePickerStyle(CompactDatePickerStyle())
                        
                        HStack {
                            Text("所要時間")
                            Spacer()
                            Picker("所要時間", selection: $duration) {
                                ForEach([15, 30, 45, 60, 90, 120], id: \.self) { minutes in
                                    Text("\(minutes)分").tag(minutes)
                                }
                            }
                            .pickerStyle(MenuPickerStyle())
                        }
                    }
                    .padding()
                    .background(Color.white)
                    .cornerRadius(10)
                    .padding(.horizontal)
                    
                    Button(action: {
                        addToSchedule()
                        dismiss()
                    }) {
                        Text("予定に追加")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.blue)
                            .cornerRadius(10)
                    }
                    .padding(.horizontal)
                    
                    Spacer()
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("キャンセル") {
                        dismiss()
                    }
                }
            }
        }
    }
    
    private func addToSchedule() {
        let calendar = Calendar.current
        let dateComponents = calendar.dateComponents([.year, .month, .day], from: selectedDate)
        let timeComponents = calendar.dateComponents([.hour, .minute], from: selectedTime)
        
        var combinedComponents = DateComponents()
        combinedComponents.year = dateComponents.year
        combinedComponents.month = dateComponents.month
        combinedComponents.day = dateComponents.day
        combinedComponents.hour = timeComponents.hour
        combinedComponents.minute = timeComponents.minute
        
        guard let scheduledTime = calendar.date(from: combinedComponents) else { return }
        
        let schedule = Schedule(
            title: todo.title,
            time: scheduledTime,
            duration: duration,
            memo: "今週のToDoから追加",
            color: "#007AFF"
        )
        
        let dateKey = calendar.startOfDay(for: scheduledTime)
        if allSchedules[dateKey] != nil {
            allSchedules[dateKey]!.append(schedule)
        } else {
            allSchedules[dateKey] = [schedule]
        }
        
        // 通知を設定
        NotificationManager.shared.scheduleTaskNotification(schedule: schedule)
    }
}

// Top3選択シート
struct Top3SelectionSheet: View {
    let todo: WeeklyTodo
    let todoManager: WeeklyTodoManager
    @Environment(\.dismiss) var dismiss
    
    var body: some View {
        NavigationView {
            ZStack {
                Color(hex: "D4E1E8")!.ignoresSafeArea()
                
                VStack(spacing: 20) {
                    Text("最重要タスクに設定")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(Color(hex: "2A0800")!)
                        .padding(.top, 20)
                    
                    Text("「\(todo.title)」を最重要タスクの何番目に設定しますか？")
                        .font(.system(size: 16))
                        .foregroundColor(Color(hex: "2A0800")!)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                    
                    VStack(spacing: 12) {
                        ForEach(1...3, id: \.self) { priority in
                            Button(action: {
                                todoManager.setTop3(todo, priority: priority)
                                dismiss()
                            }) {
                                HStack {
                                    Text("\(priority)")
                                        .font(.system(size: 18, weight: .bold))
                                        .foregroundColor(.white)
                                        .frame(width: 30, height: 30)
                                        .background(Color.orange)
                                        .clipShape(Circle())
                                    
                                    Text("\(priority)番目")
                                        .font(.system(size: 18, weight: .medium))
                                        .foregroundColor(Color(hex: "2A0800")!)
                                    
                                    Spacer()
                                    
                                    Image(systemName: "chevron.right")
                                        .foregroundColor(.gray)
                                }
                                .padding()
                                .background(Color.white)
                                .cornerRadius(10)
                            }
                        }
                    }
                    .padding(.horizontal)
                    
                    Spacer()
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("キャンセル") {
                        dismiss()
                    }
                }
            }
        }
    }
}

// 今週のToDo選択画面
struct WeeklyTodoSelectionView: View {
    @ObservedObject var todoManager: WeeklyTodoManager
    let onSelect: (WeeklyTodo) -> Void
    @Environment(\.dismiss) var dismiss
    
    var body: some View {
        NavigationView {
            ZStack {
                Color(hex: "D4E1E8")!.ignoresSafeArea()
                
                VStack(spacing: 0) {
                    // ヘッダー
                    HStack {
                        Text("今週のToDoから選択")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundColor(Color(hex: "2A0800")!)
                        Spacer()
                    }
                    .padding()
                    .background(Color.white)
                    .shadow(color: .black.opacity(0.1), radius: 2, y: 1)
                    
                    ScrollView {
                        VStack(spacing: 16) {
                            // Top3セクション
                            if !todoManager.getTop3Todos().isEmpty {
                                VStack(alignment: .leading, spacing: 12) {
                                    HStack {
                                        Text("最重要タスク Top3")
                                            .font(.system(size: 18, weight: .bold))
                                            .foregroundColor(Color(hex: "2A0800")!)
                                        Spacer()
                                    }
                                    
                                    ForEach(todoManager.getTop3Todos()) { todo in
                                        WeeklyTodoSelectionRow(todo: todo, onSelect: onSelect)
                                    }
                                }
                                .padding()
                                .background(Color.white)
                                .cornerRadius(18)
                                .shadow(color: .black.opacity(0.08), radius: 4, x: 0, y: 2)
                            }
                            
                            // 通常のToDoセクション
                            VStack(alignment: .leading, spacing: 12) {
                                HStack {
                                    Text("今週のToDo")
                                        .font(.system(size: 18, weight: .bold))
                                        .foregroundColor(Color(hex: "2A0800")!)
                                    Spacer()
                                }
                                
                                if todoManager.getRegularTodos().isEmpty {
                                    Text("ToDoがありません")
                                        .foregroundColor(.gray)
                                        .padding()
                                } else {
                                    ForEach(todoManager.getRegularTodos()) { todo in
                                        WeeklyTodoSelectionRow(todo: todo, onSelect: onSelect)
                                    }
                                }
                            }
                            .padding()
                            .background(Color.white)
                            .cornerRadius(18)
                            .shadow(color: .black.opacity(0.08), radius: 4, x: 0, y: 2)
                        }
                        .padding()
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("キャンセル") {
                        dismiss()
                    }
                }
            }
        }
    }
}

// 今週のToDo選択行
struct WeeklyTodoSelectionRow: View {
    let todo: WeeklyTodo
    let onSelect: (WeeklyTodo) -> Void
    
    var body: some View {
        Button(action: { onSelect(todo) }) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(todo.title)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(Color(hex: "2A0800")!)
                        .multilineTextAlignment(.leading)
                    
                    HStack {
                        Text("\(todo.duration)分")
                            .font(.system(size: 12))
                            .foregroundColor(.gray)
                        
                        if todo.isTop3 {
                            Text("\(todo.priority)")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(.white)
                                .frame(width: 20, height: 20)
                                .background(Color.orange)
                                .clipShape(Circle())
                            
                            Text("最重要タスク")
                                .font(.system(size: 12))
                                .foregroundColor(.orange)
                        }
                    }
                }
                
                Spacer()
                
                Image(systemName: "chevron.right")
                    .foregroundColor(.gray)
                    .font(.system(size: 14))
            }
            .padding()
            .background(Color.white.opacity(0.5))
            .cornerRadius(10)
        }
        .buttonStyle(PlainButtonStyle())
    }
}

// 週設定シート
struct WeekSettingsSheet: View {
    @ObservedObject var todoManager: WeeklyTodoManager
    @Environment(\.dismiss) var dismiss
    
    private let weekdays = [
        (0, "日曜日"),
        (1, "月曜日"),
        (2, "火曜日"),
        (3, "水曜日"),
        (4, "木曜日"),
        (5, "金曜日"),
        (6, "土曜日")
    ]
    
    var body: some View {
        NavigationView {
            ZStack {
                Color(hex: "D4E1E8")!.ignoresSafeArea()
                
                VStack(spacing: 20) {
                    Text("週の開始日を設定")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(Color(hex: "2A0800")!)
                        .padding(.top, 20)
                    
                    Text("今週の開始日を選択してください")
                        .font(.system(size: 16))
                        .foregroundColor(Color(hex: "2A0800")!)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                    
                    VStack(spacing: 12) {
                        ForEach(weekdays, id: \.0) { day in
                            Button(action: {
                                todoManager.setWeekStartDay(day.0)
                                dismiss()
                            }) {
                                HStack {
                                    Text(day.1)
                                        .font(.system(size: 18, weight: .medium))
                                        .foregroundColor(Color(hex: "2A0800")!)
                                    
                                    Spacer()
                                    
                                    if todoManager.weekStartDay == day.0 {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundColor(.blue)
                                            .font(.system(size: 20))
                                    } else {
                                        Image(systemName: "circle")
                                            .foregroundColor(.gray)
                                            .font(.system(size: 20))
                                    }
                                }
                                .padding()
                                .background(Color.white)
                                .cornerRadius(10)
                            }
                        }
                    }
                    .padding(.horizontal)
                    
                    Spacer()
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("キャンセル") {
                        dismiss()
                    }
                }
            }
        }
    }
}

// カテゴリー変更シート
struct CategoryChangeSheet: View {
    let goal: Goal?
    let goalCategories: [GoalCategory]
    let onSave: (String) -> Void
    let onCancel: () -> Void
    @State private var selectedCategoryName: String = ""
    @State private var newCategoryName: String = ""
    @State private var showNewCategoryInput = false
    @Environment(\.dismiss) var dismiss
    
    var body: some View {
        NavigationView {
            ZStack {
                Color(hex: "D4E1E8")!.ignoresSafeArea()
                
                VStack(spacing: 20) {
                    Text("カテゴリーを変更")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(Color(hex: "2A0800")!)
                        .padding(.top, 20)
                    
                    if let goal = goal {
                        Text("「\(goal.title)」のカテゴリーを選択")
                            .font(.system(size: 16))
                            .foregroundColor(Color(hex: "2A0800")!)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                    }
                    
                    // 既存のカテゴリー一覧
                    VStack(spacing: 12) {
                        ForEach(goalCategories.filter { !$0.isHidden }, id: \.id) { category in
                            Button(action: {
                                selectedCategoryName = category.name
                                onSave(category.name)
                                dismiss()
                            }) {
                                HStack {
                                    Text(category.name)
                                        .font(.system(size: 18, weight: .medium))
                                        .foregroundColor(Color(hex: "2A0800")!)
                                    
                                    Spacer()
                                    
                                    if goal?.categoryName == category.name {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundColor(.blue)
                                            .font(.system(size: 20))
                                    } else {
                                        Image(systemName: "circle")
                                            .foregroundColor(.gray)
                                            .font(.system(size: 20))
                                    }
                                }
                                .padding()
                                .background(Color.white)
                                .cornerRadius(10)
                            }
                        }
                        
                        // 新しいカテゴリーを追加
                        Button(action: {
                            showNewCategoryInput = true
                        }) {
                            HStack {
                                Image(systemName: "plus.circle.fill")
                                    .foregroundColor(.blue)
                                    .font(.system(size: 20))
                                
                                Text("新しいカテゴリーを追加")
                                    .font(.system(size: 18, weight: .medium))
                                    .foregroundColor(.blue)
                                
                                Spacer()
                            }
                            .padding()
                            .background(Color.white)
                            .cornerRadius(10)
                        }
                    }
                    .padding(.horizontal)
                    
                    Spacer()
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("キャンセル") {
                        onCancel()
                        dismiss()
                    }
                }
            }
            .alert("新しいカテゴリー", isPresented: $showNewCategoryInput) {
                TextField("カテゴリー名", text: $newCategoryName)
                Button("追加") {
                    if !newCategoryName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        onSave(newCategoryName.trimmingCharacters(in: .whitespacesAndNewlines))
                        dismiss()
                    }
                }
                Button("キャンセル", role: .cancel) {
                    newCategoryName = ""
                }
            } message: {
                Text("新しいカテゴリー名を入力してください")
            }
        }
    }
}

// ご褒美編集シート
struct RewardEditSheet: View {
    let goal: Goal
    let onSave: (Goal) -> Void
    let onCancel: () -> Void
    @Environment(\.dismiss) var dismiss
    
    @State private var rewardDescription: String
    @State private var selectedTemplates: [RewardTaskTemplate]
    @State private var showTemplatePicker = false
    @StateObject private var taskTemplateManager = TaskTemplateManager.shared
    
    init(goal: Goal, onSave: @escaping (Goal) -> Void, onCancel: @escaping () -> Void) {
        self.goal = goal
        self.onSave = onSave
        self.onCancel = onCancel
        
        print("DEBUG: RewardEditSheet init - goal.title: \(goal.title)")
        print("DEBUG: RewardEditSheet init - goal.reward: \(goal.reward?.description ?? "nil")")
        
        // 初期化時に状態変数を設定
        if let reward = goal.reward {
            self._rewardDescription = State(initialValue: reward.description)
            self._selectedTemplates = State(initialValue: reward.taskTemplates)
            print("DEBUG: RewardEditSheet init - reward.description: \(reward.description)")
            print("DEBUG: RewardEditSheet init - reward.taskTemplates.count: \(reward.taskTemplates.count)")
        } else {
            self._rewardDescription = State(initialValue: "")
            self._selectedTemplates = State(initialValue: [])
            print("DEBUG: RewardEditSheet init - no reward, using empty values")
        }
    }
    
    var body: some View {
        NavigationView {
            VStack(spacing: 20) {
                // ヘッダー
                HStack {
                    Button("キャンセル") {
                        onCancel()
                    }
                    .foregroundColor(Color(hex: "2A0800")!)
                    
                    Spacer()
                    
                    Text("ご褒美を編集")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(Color(hex: "2A0800")!)
                    
                    Spacer()
                    
                    Button("保存") {
                        saveReward()
                    }
                    .foregroundColor(Color(hex: "2A0800")!)
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
                
                // コンテンツ
                ScrollView {
                    VStack(spacing: 20) {
                        rewardDescriptionSection
                        templateSelectionSection
                    }
                    .padding(.horizontal, 20)
                }
                
                Spacer()
            }
            .background(Color(hex: "D4E1E8")!.ignoresSafeArea())
        }
        .sheet(isPresented: $showTemplatePicker) {
            TaskTemplateSelectionView(
                templateManager: taskTemplateManager,
                onSelect: { template in
                    let rewardTemplate = RewardTaskTemplate(
                        templateId: template.id,
                        templateTitle: template.title,
                        pointsToEarn: 10
                    )
                    selectedTemplates.append(rewardTemplate)
                    showTemplatePicker = false
                },
                showAddButton: false,
                enableEdit: false
            )
        }
    }
    
    private func saveReward() {
        let updatedGoal = Goal(
            id: goal.id,
            title: goal.title,
            startDate: goal.startDate,
            endDate: goal.endDate,
            isCompleted: goal.isCompleted,
            memo: goal.memo,
            period: goal.period,
            categoryName: goal.categoryName,
            isHidden: goal.isHidden,
            reward: GoalReward(
                description: rewardDescription,
                taskTemplates: selectedTemplates
            )
        )
        onSave(updatedGoal)
        dismiss()
    }
    
    private var rewardDescriptionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("ご褒美の説明")
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(Color(hex: "2A0800")!)
            
            TextField("例: 新しいゲームを買う", text: $rewardDescription)
                .font(.system(size: 16))
                .padding(12)
                .background(Color.white)
                .cornerRadius(10)
        }
        .padding(.horizontal, 20)
    }
    
    private var templateSelectionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("ポイント目標を設定")
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(Color(hex: "2A0800")!)
            
            Button(action: { showTemplatePicker = true }) {
                HStack {
                    Text("タスクテンプレートを選択")
                        .font(.system(size: 16))
                        .foregroundColor(Color(hex: "2A0800")!)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .foregroundColor(.gray)
                }
                .padding(12)
                .background(Color.white)
                .cornerRadius(10)
            }
            
            if !selectedTemplates.isEmpty {
                VStack(spacing: 8) {
                    ForEach(selectedTemplates, id: \.id) { template in
                        RewardTaskTemplateRow(
                            template: template,
                            onDelete: {
                                selectedTemplates.removeAll { $0.id == template.id }
                            },
                            onPointsChange: { newPoints in
                                if let idx = selectedTemplates.firstIndex(where: { $0.id == template.id }) {
                                    selectedTemplates[idx].pointsToEarn = newPoints
                                }
                            }
                        )
                    }
                }
            }
        }
        .padding(.horizontal, 20)
    }
}
