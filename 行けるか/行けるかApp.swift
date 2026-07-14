import SwiftUI
import UserNotifications

@main
struct TheTimeBoxingApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    
    var body: some Scene {
        WindowGroup {
            ContentView()
                .preferredColorScheme(.light)
        }
    }
}

class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey : Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }
    
    // 通知をタップした時の処理
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        let userInfo = response.notification.request.content.userInfo
        
        // 通知から日付情報を取得
        if let scheduleDateString = userInfo["scheduleDate"] as? String {
            UserDefaults.standard.set(scheduleDateString, forKey: "notificationScheduleDate")
        } else {
            // 日付情報がない場合は今日の日付を使用
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy-MM-dd"
            UserDefaults.standard.set(formatter.string(from: Date()), forKey: "notificationScheduleDate")
        }
        
        // 通知をタップした時に「予定を確認」画面を開くためのフラグを設定
        UserDefaults.standard.set(true, forKey: "openScheduleViewFromNotification")
        UserDefaults.standard.set(Date(), forKey: "notificationTappedTime")
        
        completionHandler()
    }
    
    // アプリがフォアグラウンドにある時の通知表示
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .badge])
    }
} 