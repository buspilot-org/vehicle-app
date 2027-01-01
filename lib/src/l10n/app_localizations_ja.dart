// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Japanese (`ja`).
class AppLocalizationsJa extends AppLocalizations {
  AppLocalizationsJa([String locale = 'ja']) : super(locale);

  @override
  String get appTitle => 'バスパイロット クルー';

  @override
  String get notificationText => '位置情報を送信中です';

  @override
  String get notificationChannelName => '位置情報の送信';

  @override
  String get loadingText => '読み込み中…';

  @override
  String get openButton => '開く';

  @override
  String get saveButton => '保存';

  @override
  String get cancelButton => 'キャンセル';

  @override
  String get refreshButton => '更新';

  @override
  String get clearButton => '消去';

  @override
  String get doneButton => '完了';

  @override
  String get bleDebugTitle => 'BLEタグ（デバッグ）';

  @override
  String get deviceStatusTitle => '端末の状態';

  @override
  String get settingsTitle => '設定';

  @override
  String get settingsTheme => '画面の色';

  @override
  String get themeAuto => '自動';

  @override
  String get themeLight => 'ライト';

  @override
  String get themeDark => 'ダーク';

  @override
  String get settingsMapTheme => '地図の見た目';

  @override
  String get mapThemeStandard => '標準';

  @override
  String get mapThemeGoldenHour => '夕暮れ';

  @override
  String get mapThemeQuiet => 'すっきり';

  @override
  String get mapThemeHint => '「すっきり」は色がひかえめで、建物は立体になりません。';

  @override
  String get mapThemeCarHint => '車の画面（Android Auto）の地図にも使われます。';

  @override
  String get themeAutoHint => '自動は端末の設定に合わせます';

  @override
  String get licencesTooltip => 'ライセンス';

  @override
  String get permissionsMissingTitle => '許可が必要です';

  @override
  String get permissionsMissingBody => '許可がないと位置情報を送信できません。';

  @override
  String get fixButton => '設定する';

  @override
  String get settingsIncompleteTitle => '設定が完了していません';

  @override
  String get settingsIncompleteBody => 'BuspilotのアドレスとIDを確認してください。';

  @override
  String get trackingOn => '位置情報を送信中です';

  @override
  String get trackingOff => '位置情報を送信していません';

  @override
  String get trackingOnBody => '位置情報はBuspilotに送信されます。バスの駐車中はGPSを止めます。';

  @override
  String get trackingOffBody => '位置情報は送信されません。';

  @override
  String get startTracking => '送信を開始';

  @override
  String get stopTracking => '送信を停止';

  @override
  String get companionTitle => 'タグと端末の状態';

  @override
  String get companionRunning => 'バックグラウンドで動作中';

  @override
  String get companionNotRunning => '停止中';

  @override
  String get eventsTitle => 'Buspilotエンジンへのイベント送信';

  @override
  String eventsCounts(int waiting, int sent) {
    return '送信待ち $waiting件 · 送信済み $sent件';
  }

  @override
  String eventsLastSent(String time) {
    return '最終送信 $time';
  }

  @override
  String eventsDropped(int count) {
    return '$count件を破棄（キューが満杯）';
  }

  @override
  String get eventsNoEngine => 'エンジンURLが未設定です。イベントは記録されません。';

  @override
  String eventsRetry(String time) {
    return '$timeに再送信します';
  }

  @override
  String get tagsTitle => 'タグ';

  @override
  String get tagsNotConfigured => 'タグIDが未設定のため、検出していません';

  @override
  String tagsOnBoard(int count) {
    return '車内に$count個';
  }

  @override
  String get batteryTitle => 'バッテリー';

  @override
  String get needsAttention => '確認が必要です';

  @override
  String get deviceIdLabel => 'デバイスID';

  @override
  String get lastUploadTitle => '位置情報の最終送信';

  @override
  String get lastUploadNone => 'ログに記録がありません';

  @override
  String get sdkLogTitle => '位置情報の送信記録';

  @override
  String sdkLogEntries(int count) {
    return '$count件';
  }

  @override
  String get tagScanStopped => '停止中';

  @override
  String get tagScanScanning => '検出中';

  @override
  String get tagScanWaitingForBluetooth => 'Bluetoothを待っています';

  @override
  String get tagScanLocationOff => '位置情報がオフです';

  @override
  String get tagScanNoPermission => '付近のデバイスの許可がありません';

  @override
  String get tagScanNotConfigured => 'タグIDが未設定です';

  @override
  String get tagScanBusy => '別の検出が動作中です';

  @override
  String get tagScanError => '検出を再試行しています';

  @override
  String get warningShortBatteryHot => 'バッテリー高温';

  @override
  String get warningShortFullCharge => '100%の状態が長く続いています';

  @override
  String get warningShortBatteryHealth => 'バッテリーの劣化';

  @override
  String get serverUrlLabel => 'Buspilotのアドレス';

  @override
  String get serverUrlHelper => 'この端末がバスの位置を送る先です';

  @override
  String get sectionSending => '位置情報の送信先';

  @override
  String get serverUrlOld =>
      '以前のアドレスのようです。Buspilotのアドレスは /v1/positions で終わります。';

  @override
  String get deviceIdTooShort =>
      'このIDはBuspilotには短すぎます。新しいIDを作成して、Buspilot Officeでこのバスに入力してください。';

  @override
  String get settingsUpdateTitle => '設定の更新が必要です';

  @override
  String get settingsUpdateBody => 'この端末の設定を事務所に確認してもらってください。位置情報は今まで通り送られます。';

  @override
  String get setupOldAddress =>
      'バスの位置情報の送信先が新しくなりました。運行は今まで通りできます。時間のあるときに、事務所で新しい設定用 QR コードを読み取ってください。';

  @override
  String get deviceIdHelper => 'Officeで、このバスに同じIDを入力してください';

  @override
  String get newRandomId => '新しいIDを作成';

  @override
  String get sectionPositions => '位置情報';

  @override
  String get accuracyLabel => '精度';

  @override
  String get accuracyHelper =>
      '高：下の間隔でGPSを使います（おすすめ）。最高：GPSの測位ごとに送信します（約1秒に1回）。';

  @override
  String get accuracyHighest => '最高';

  @override
  String get accuracyHigh => '高（GPS）';

  @override
  String get accuracyMedium => '中（約100 m）';

  @override
  String get accuracyLow => '低（約1 km）';

  @override
  String get intervalLabel => '間隔（秒）';

  @override
  String get intervalHelper => '走行中に位置情報を送る間隔';

  @override
  String get distanceLabel => '距離（メートル）';

  @override
  String get distanceHelper =>
      '0 = 間隔を使います（おすすめ）。0より大きい場合：この距離を移動するたびに送信し、間隔は使いません。';

  @override
  String get pauseGpsTitle => '駐車中はGPSを止める';

  @override
  String get pauseGpsSubtitle => 'バッテリーを節約します。端末がしばらく動かないとGPSを止め、バスが動くと再開します。';

  @override
  String get parkedAfterLabel => '駐車と判断するまで（秒）';

  @override
  String get parkedAfterHelper => '停留所や信号での停車より長くしてください';

  @override
  String get heartbeatLabel => '駐車中に位置情報を送る間隔（秒）';

  @override
  String get heartbeatHelper => '0 = 送りません。送るたびにGPSを短時間オンにします。';

  @override
  String get sectionEngine => 'Buspilotエンジン';

  @override
  String get engineUrlLabel => 'エンジンURL';

  @override
  String get engineUrlHelper =>
      'タグと端末のイベントを受け取ります。空欄の場合、イベントは端末に保存され、URLを設定すると送信されます。';

  @override
  String get vehicleTokenLabel => '車両トークン';

  @override
  String get vehicleTokenHelper => '事業者がこのバス用に発行したトークン';

  @override
  String get hideButton => '非表示';

  @override
  String get showButton => '表示';

  @override
  String get iBeaconLabel => 'iBeacon UUID';

  @override
  String get iBeaconHelper => '1行に1つ。ここに入力したタグだけを報告します。';

  @override
  String get eddystoneLabel => 'Eddystoneネームスペース';

  @override
  String get eddystoneHelper => '1行に1つ、16進数20桁。UUIDもネームスペースもない場合、タグは検出しません。';

  @override
  String get settingsPrivacyNote =>
      '設定はこの端末にだけ保存されます。アプリは、バスの位置・速度・進行方向・バッテリー残量、タグID、バッテリーの状態をBuspilotに送ります。名前などの個人情報は送りません。';

  @override
  String get errServerUrlEmpty => 'Buspilotのアドレスを入力してください。';

  @override
  String errUrlNotFull(String example) {
    return 'URLを省略せずに入力してください。例：$example';
  }

  @override
  String get errUrlHttp => 'https:// を使ってください。http:// はデバッグ版でのみ使えます。';

  @override
  String get errUrlScheme => 'URLは https:// で始めてください';

  @override
  String get errUrlUserInfo => 'URLにユーザー名やパスワードを入れないでください。';

  @override
  String get errUrlFragment => 'URLから # 以降を削除してください。';

  @override
  String get errUrlQuery => 'URLから ? 以降を削除してください。';

  @override
  String get errDeviceIdEmpty => 'デバイスIDを入力してください。';

  @override
  String errMaxChars(int max) {
    return '$max文字以内で入力してください。';
  }

  @override
  String get errDeviceIdChars => '半角英数字、ピリオド、ハイフン、アンダースコアだけを使ってください。';

  @override
  String errSecondsRange(int min, int max) {
    return '$min〜$max秒の範囲で入力してください。';
  }

  @override
  String errMetresRange(int max) {
    return '0〜$maxメートルの範囲で入力してください。';
  }

  @override
  String get errHeartbeatEmpty => '秒数を入力してください（0 = 送らない）。';

  @override
  String errHeartbeatRange(int min, int max) {
    return '0（送らない）か、$min〜$max秒の範囲で入力してください。';
  }

  @override
  String get errTokenChars => 'スペースを入れずに、半角英数字と記号だけを使ってください。';

  @override
  String errNotIBeacon(String id) {
    return 'iBeacon UUIDの形式ではありません：$id';
  }

  @override
  String errNotEddystone(String id) {
    return 'Eddystoneネームスペース（16進数20桁）の形式ではありません：$id';
  }

  @override
  String get permissionsTitle => '許可';

  @override
  String get permissionsIntro =>
      'この端末は、画面が消えているときもバスの位置をBuspilotに送ります。送るのは、バスの場所・速度・向きと、端末の電池の残りです。次の項目を許可してください。';

  @override
  String get allowButton => '許可する';

  @override
  String get openSettingsButton => '設定を開く';

  @override
  String get stepNotificationsTitle => '通知';

  @override
  String get stepNotificationsText => 'バスの位置を共有している間は、通知でお知らせします。';

  @override
  String get stepLocationTitle => '位置情報';

  @override
  String get stepLocationText => 'バスの位置を知るために必要です。「正確」を選んでください。';

  @override
  String get stepLocationDeniedText =>
      '位置情報が許可されていません。アプリの設定を開いて、正確な位置情報を許可してください。';

  @override
  String get stepLocationAlwaysTitle => '位置情報を常に許可';

  @override
  String get stepLocationAlwaysText =>
      '「常に許可」を選んでください。画面が消えていても位置を共有し、端末の再起動後も自動で再開します。';

  @override
  String get stepLocationAlwaysSettingsHint => 'アプリの設定で「権限 › 位置情報」を開いてください。';

  @override
  String get stepActivityTitle => '身体活動';

  @override
  String get stepActivityText => 'バスが止まっているときは、位置の測定を止めてバッテリーを節約します。';

  @override
  String get stepLocationOnTitle => '位置情報をオン';

  @override
  String get stepLocationOnText => '端末の設定で位置情報をオンにしてください。';

  @override
  String get stepBatteryTitle => 'バッテリーの最適化をオフ';

  @override
  String get stepBatteryText => '省電力のために端末が位置の共有を止めないようにします。';

  @override
  String get stepNearbyTitle => '付近のデバイス（おすすめ）';

  @override
  String get stepNearbyText => '車内のBluetoothタグを検出するために必要です。タグを使わないバスでは不要です。';

  @override
  String get iphoneStepLocationOnText =>
      '「設定」›「プライバシーとセキュリティ」›「位置情報サービス」を開いて、オンにしてください。';

  @override
  String get iphoneFixLocationWhy =>
      '位置情報がないと、利用者にバスの位置が見えません。許可して、「正確な位置情報」をオンにしてください。';

  @override
  String get iphoneStepLocationText =>
      'バスの位置を知るために必要です。「アプリの使用中は許可」を選び、「正確な位置情報」はオンのままにしてください。';

  @override
  String get iphoneStepAlwaysTitle => '位置情報を常に許可（おすすめ）';

  @override
  String get iphoneStepAlwaysText => 'アプリが自動で終了したときも、位置の共有を続けやすくなります。';

  @override
  String get iphoneStepsNeeded => '手順1と2が必要です';

  @override
  String get stepsNeeded => '手順1〜6が必要です';

  @override
  String get leaveKioskTitle => 'Buspilot Crewだけの表示を終えますか';

  @override
  String get leaveKioskBody =>
      'ほかのアプリや端末の設定がまた使えるようになります。再起動しても、もう一度開始するまではオフのままです。';

  @override
  String get leaveKioskButton => '終える';

  @override
  String kioskProblem(String detail) {
    return '変更できませんでした：$detail';
  }

  @override
  String get kioskAndroidOnly => 'Androidの端末でのみ使えます。';

  @override
  String get settingsNotOpened => '設定を開けませんでした。もう一度試すか、事務所に相談してください。';

  @override
  String get tileLocation => '位置情報';

  @override
  String get valueAllowed => '許可済み';

  @override
  String get valueNotAllowed => '未許可';

  @override
  String get valueOff => 'オフ';

  @override
  String get tileConnection => '通信';

  @override
  String get valueOnline => 'オンライン';

  @override
  String get valueOffline => 'オフライン';

  @override
  String get valueCharging => '充電中';

  @override
  String get valueFull => '満充電';

  @override
  String get tileBackground => '画面オフのとき';

  @override
  String get valueRuns => '動き続けます';

  @override
  String get valueRestricted => '止まることがあります';

  @override
  String get tileLastSent => '最後の送信';

  @override
  String get valueNotSharing => 'いまは共有していません';

  @override
  String get valueSendFailed => '前回は届きませんでした';

  @override
  String agoSeconds(int n) {
    return '$n秒前';
  }

  @override
  String agoMinutes(int n) {
    return '$n分前';
  }

  @override
  String agoHours(int n) {
    return '$n時間前';
  }

  @override
  String atTime(String time) {
    return '$time';
  }

  @override
  String get tileWaiting => '送信待ち';

  @override
  String waitingCount(int n) {
    return '$n件';
  }

  @override
  String get tileNeedsHelp => '直し方を見る';

  @override
  String get tileDetails => 'タップで詳しく';

  @override
  String appVersionLine(String version) {
    return 'アプリのバージョン $version';
  }

  @override
  String get phoneCodeLabel => '事務所に伝える端末コード';

  @override
  String get copyTooltip => 'コピー';

  @override
  String get copiedMessage => 'コピーしました。';

  @override
  String get fixLocationWhy => '位置情報がないと、利用者にバスの位置が見えません。「常に許可」にしてください。';

  @override
  String get fixLocationOffWhy => 'この端末の位置情報がオフになっています。設定でオンにしてください。';

  @override
  String get fixOfflineWhy =>
      'いまインターネットにつながっていません。モバイルデータかWi-Fiを確かめてください。つながると、アプリが自動でまた送ります。';

  @override
  String get fixBackgroundWhy =>
      '電池を節約するため、画面を消すとアプリが止まることがあります。利用者がバスを見続けられるように、動き続けることを許可してください。';

  @override
  String get fixSendFailedWhy =>
      '最後の位置が届きませんでした。インターネットにつながっていれば、アプリが自動でもう一度送ります。';

  @override
  String get allowRunningButton => '許可する';

  @override
  String get oneBusActive => 'この端末はBuspilot Crewだけを表示しています。';

  @override
  String get oneBusChange => '変更する';

  @override
  String get oneBusTitle => 'このバス専用の端末にする';

  @override
  String get oneBusSubtitle => 'バスに置いたままの端末で、Buspilot Crewだけを表示します';

  @override
  String get oneBusIntro => 'いつも同じバスに置いておく端末向けです。事務所で一度だけ設定します。';

  @override
  String get oneBusWhatApps =>
      '端末にはBuspilot Crewだけが表示され、ほかのアプリや端末の設定は開けなくなります。';

  @override
  String get oneBusWhatBootOwner => '電源を入れると、Buspilot Crewが自動で起動します。';

  @override
  String get oneBusWhatBootPinned =>
      '事務所での本格的な設定がない端末では、アプリを画面に固定するだけです。固定はAndroidの操作で外せます。電源を入れたあとは、Buspilot Crewをご自分で開いてください。';

  @override
  String get oneBusWhatLeave => '終えるときは、この画面に戻って「終える」ボタンを長押しします。';

  @override
  String get oneBusStart => '開始する';

  @override
  String get oneBusInactive => 'まだ開始していません。この端末では、ほかのアプリも使えます。';

  @override
  String introStepOf(int n, int total) {
    return 'ステップ $n/$total';
  }

  @override
  String get introStart => 'はじめる';

  @override
  String get introNext => '次へ';

  @override
  String get introLater => 'あとで';

  @override
  String get introGo => 'はじめる';

  @override
  String get introWelcomeTitle => 'Buspilot Crewへようこそ';

  @override
  String get introWelcomeBody =>
      '運転しているあいだ、このアプリが利用者にバスの位置を知らせます。利用者は、バスがいつ来るかがわかります。知らせるのは運転中だけです。';

  @override
  String get introPrivacyTitle => 'あなたのプライバシー';

  @override
  String get introPrivacyOnlyDrive => 'バスの位置を送るのは、今日の運行中だけです。';

  @override
  String get introPrivacyNotHome => '家にいるときや、仕事のあとは送りません。';

  @override
  String get introPrivacyNotYou => '送るのはバスの位置です。あなた個人の動きを追うことはありません。';

  @override
  String get introConnectTitle => 'この端末を事務所とつなぐ';

  @override
  String get introNoCode => 'コードがありません';

  @override
  String get introNoCodeBody =>
      '事務所に、アプリを設定するためのコードを見せてもらってください。Buspilot Officeの「スマートフォンを接続」にあります。読み取るだけで、入力は要りません。';

  @override
  String introHello(String name) {
    return '$nameさん、ようこそ';
  }

  @override
  String get introHelloNoName => 'ようこそ';

  @override
  String get introLocationTitle => '位置情報を「常に許可」';

  @override
  String get introLocationWhy => '画面を消しても、利用者がバスを見失わないようにします。利用者に見えるのは運行中だけです。';

  @override
  String get introLocationOnTitle => '位置情報をオンにする';

  @override
  String get introLocationOnWhy => 'この端末の位置情報がオフになっています。オンのときだけ、利用者にバスが見えます。';

  @override
  String get introMotionTitle => '動きの検知';

  @override
  String get introMotionWhy => 'バスが止まっているときに気づいて、電池を節約します。';

  @override
  String get introNotificationsTitle => '通知';

  @override
  String get introNotificationsWhy => '運行中であることや、事務所からのお知らせを表示します。';

  @override
  String get introBackgroundTitle => '画面を消しても止まらないようにする';

  @override
  String get introBackgroundWhy =>
      '電池を節約する機能が、運行中にアプリを止めてしまうことがあります。許可すると、それを防げます。';

  @override
  String get introAllowed => '許可されました。ありがとうございます。';

  @override
  String get introPracticeTitle => '一度ためしてみましょう';

  @override
  String get introPracticeBody =>
      '運行の前に、アプリが端末の準備を確認します。こんな画面です。今は何も事務所に送りません。';

  @override
  String get introPracticeLater => '運行を始めると、バスの位置が届いているか、利用者からバスが見えるかも確認します。';

  @override
  String get introMorningTitle => '運行の流れ';

  @override
  String get introMorningBody => '4つのステップです。毎回アプリが案内します。';

  @override
  String get introMorningOpen => 'Buspilot Crewを開きます。';

  @override
  String get introMorningStart => '乗るバスの「運行を始める」を押します。';

  @override
  String get introMorningCheck => '出発前の点検に答えます。';

  @override
  String get introMorningEnd => '運転します。終わったら「運行を終える」を押します。';

  @override
  String get howItWorksMenu => '使い方';

  @override
  String get oneBusStartTitle => 'この端末でBuspilot Crewだけを表示しますか';

  @override
  String get oneBusStartBody => 'この端末を使うすべての人に関わる変更です。この画面でいつでも終えられます。';

  @override
  String get noReadingYet => 'まだ読み取っていません';

  @override
  String get batteryLevel => '残量';

  @override
  String get batteryStatus => '状態';

  @override
  String get batteryPowerSource => '電源';

  @override
  String get batteryTemperature => '温度';

  @override
  String get batteryHealth => '健全性';

  @override
  String get batteryVoltage => '電圧';

  @override
  String get batteryChargeCycles => '充電回数';

  @override
  String get chargeStatusCharging => '充電中';

  @override
  String get chargeStatusDischarging => '放電中';

  @override
  String get chargeStatusFull => '満充電';

  @override
  String get chargeStatusNotCharging => '充電していません';

  @override
  String get unknownValue => '不明';

  @override
  String get powerSourceNone => 'なし';

  @override
  String get powerSourceAc => '充電器';

  @override
  String get powerSourceUsb => 'USB';

  @override
  String get powerSourceWireless => 'ワイヤレス';

  @override
  String get powerSourceDock => 'ドック';

  @override
  String get healthGood => '良好';

  @override
  String get healthOverheat => '過熱';

  @override
  String get healthDead => '使用不可';

  @override
  String get healthOverVoltage => '過電圧';

  @override
  String get healthFailure => '故障';

  @override
  String get healthCold => '低温';

  @override
  String get longPressToLeaveKiosk => '長押しで終えます。';

  @override
  String get leaveKioskLongPressButton => '終える（長押し）';

  @override
  String warnBatteryHot(String temperature, String limit) {
    return 'バッテリーが$temperature °Cです（上限 $limit °C）。直射日光や暖房の吹き出し口から離してください。';
  }

  @override
  String warnFullCharge(String duration) {
    return '電源につないだまま100%の状態が$duration続いています。充電の上限を設定するか、エンジンがかかっている間だけ給電してください。';
  }

  @override
  String warnBatteryHealth(String health) {
    return 'Androidがバッテリーの状態を「$health」と報告しています。端末を確認し、交換を検討してください。';
  }

  @override
  String durationHoursMinutes(int hours, int minutes) {
    return '$hours時間$minutes分';
  }

  @override
  String durationMinutes(int minutes) {
    return '$minutes分';
  }

  @override
  String get errDeviceInfoAndroidOnly => '端末の情報はAndroidでのみ表示できます。';

  @override
  String errDeviceStateRead(String detail) {
    return '端末の状態を読み取れませんでした：$detail';
  }

  @override
  String get bleScanButton => '検出';

  @override
  String get bleStopButton => '停止';

  @override
  String bleState(String state) {
    return '状態：$state';
  }

  @override
  String blePresent(int count) {
    return '$count個のタグを検出中';
  }

  @override
  String bleTagSeen(String address, int seconds, int sightings) {
    return '$address · $seconds秒前 · $sightings回検出';
  }

  @override
  String get bleEvents => 'イベント';

  @override
  String errSetupFailed(String detail) {
    return '位置情報の送信を準備できませんでした：$detail';
  }

  @override
  String get errCompleteSettings => '先に設定を完了してください。';

  @override
  String errStartFailed(String detail) {
    return '送信を開始できませんでした：$detail';
  }

  @override
  String errCompanionFailed(String detail) {
    return '位置情報は送信していますが、タグと端末の状態は送信していません：$detail';
  }

  @override
  String errStopFailed(String detail) {
    return '送信を停止できませんでした：$detail';
  }

  @override
  String errApplyFailed(String detail) {
    return '設定を反映できませんでした：$detail';
  }

  @override
  String get errServiceSettingsIncomplete => '設定が完了していません。アプリを開いて設定してください。';

  @override
  String errQueueOpen(String detail) {
    return 'イベントの保存先を開けませんでした：$detail';
  }

  @override
  String errEventStore(String detail) {
    return 'イベントを保存できませんでした：$detail';
  }

  @override
  String get errEngineTimeout => 'エンジンから応答がありません（タイムアウト）';

  @override
  String errNoConnection(String detail) {
    return '接続できません：$detail';
  }

  @override
  String get errTlsHandshake => '安全な接続（TLS）を確立できませんでした';

  @override
  String errConnectionFailed(String detail) {
    return '接続できませんでした：$detail';
  }

  @override
  String get errEngineUnauthorized => 'エンジンが車両トークンを受け付けませんでした（HTTP 401）';

  @override
  String errEngineRejected(int status) {
    return 'エンジンがイベントを受け付けませんでした（HTTP $status）';
  }

  @override
  String errEventsNotSent(String detail) {
    return 'イベントを送信できませんでした：$detail';
  }

  @override
  String errQueueUpdate(String detail) {
    return 'イベントの保存先を更新できませんでした：$detail';
  }

  @override
  String get okButton => 'OK';

  @override
  String get closeButton => '閉じる';

  @override
  String get retryButton => 'もう一度';

  @override
  String get menuTooltip => 'メニュー';

  @override
  String get sending => '送信中…';

  @override
  String get someone => '別の運転手';

  @override
  String get setupTitle => 'この端末の設定';

  @override
  String get startTitle => 'ログインして始める';

  @override
  String get startIntro => '事務所に登録してもらったメールアドレスでログインします。確認コードをメールでお送りします。';

  @override
  String get startSignInButton => 'メールアドレスでログイン';

  @override
  String get startSharedTitle => '何人かで使う端末';

  @override
  String get startSharedBody =>
      '事務所に置いて何人かで使う端末は、事務所の QR コードで設定します。パソコンでBuspilot Officeを開き、「スマートフォンを接続」に表示される QR コードを読み取ってください。';

  @override
  String get pickOperatorTitle => '事業者を選ぶ';

  @override
  String get pickOperatorBody =>
      'このアカウントは、いくつかの事業者に登録されています。この端末で使う事業者を選んでください。あとで「設定をやり直す」から変えられます。';

  @override
  String get noOperatorTitle => 'まだ登録されていません';

  @override
  String noOperatorBody(String email) {
    return '$email は、まだどの事業者にも登録されていません。事務所にBuspilotへの招待をお願いしてください。';
  }

  @override
  String get noOperatorBodyNoEmail =>
      'このアカウントは、まだどの事業者にも登録されていません。事務所にBuspilotへの招待をお願いしてください。';

  @override
  String get setupIntro =>
      'パソコンでBuspilot Officeを開き、「スマートフォンを接続」に表示される QR コードを読み取ってください。';

  @override
  String get setupScanButton => 'QR コードを読み取る';

  @override
  String get setupScanTitle => '設定用 QR コード';

  @override
  String get setupScanHint => 'Buspilot Officeの QR コードにカメラを向けてください。';

  @override
  String get setupManualButton => '手入力で設定';

  @override
  String get setupManualTitle => '手入力で設定';

  @override
  String get setupManualIntro => '設定用 QR コードと同じ内容を入力します。何を入れるかは事務所に確認してください。';

  @override
  String get setupSupabaseUrl => 'ログイン用のアドレス';

  @override
  String get setupSupabaseKey => '端末用のアクセスコード';

  @override
  String get setupTraccarUrl => 'バスの位置の送り先アドレス';

  @override
  String get setupOperatorId => '事業者番号';

  @override
  String get setupDedicatedTitle => 'バスに置いておく端末';

  @override
  String get setupDedicatedBody =>
      'いつも同じバスに置いて、ログインせずに位置を共有する端末向けです。事務所のコードを読み取って設定します。';

  @override
  String get setupDedicatedButton => 'ログインせずに使う';

  @override
  String get setupConfirmTitle => 'この端末を設定しますか？';

  @override
  String setupConfirmBody(String operator) {
    return 'この端末を$operatorで使います。';
  }

  @override
  String get setupConfirmBodyNoName => 'この端末を、コードの事業者用に設定します。';

  @override
  String setupConfirmAddresses(String hosts) {
    return 'このコードの接続先:\n$hosts\n知らない接続先の場合は設定せずに、事務所に確認してください。';
  }

  @override
  String get setupConfirmButton => '設定する';

  @override
  String get phonePersonal => '個人の端末';

  @override
  String get phonePersonalBody => 'ログインしたままにします。';

  @override
  String get phoneShelf => '共用の端末';

  @override
  String get phoneShelfBody => '運行が終わるたびにログアウトします。';

  @override
  String get setupErrNotSetupCode => '端末設定用のコードではありません。事務所のコードを読み取ってください。';

  @override
  String get setupErrNewerVersion => 'このコードには新しいバージョンのアプリが必要です。アプリを更新してください。';

  @override
  String get setupErrInvalid =>
      '入力されていない項目か、合っていない項目があります。確認するか、事務所に問い合わせてください。';

  @override
  String get setupErrSecretKey => 'このコードは端末では使えません。事務所に端末設定用のコードをもらってください。';

  @override
  String get setupErrInsecure => 'このアドレスは使えません。事務所に端末設定用のコードをもらってください。';

  @override
  String get setupErrOtherService =>
      'このコードは、このアプリでは使えません。別の接続先のコードです。事務所に新しいコードをもらってください。';

  @override
  String get setupErrOtherAddress => 'このアドレスは、このアプリでは使えません。事務所に確認してください。';

  @override
  String get setUpAgainMenu => '設定をやり直す';

  @override
  String get cameraPermissionDenied =>
      'カメラへのアクセスがオフです。コードを読み取るには端末の設定で許可してください。';

  @override
  String get cameraUnavailable => '今はカメラを使えません。代わりに手入力で設定できます。';

  @override
  String get cameraBesideApp =>
      'ほかのアプリを並べて表示しているあいだは、カメラを使えません。Crewを画面いっぱいに表示してください。';

  @override
  String get codePasteHint => 'この画面にはカメラがありません。コードの文字をここに貼り付けるか入力してください。';

  @override
  String get codePasteLabel => 'コード';

  @override
  String get codePasteUse => 'このコードを使う';

  @override
  String get signInTitle => 'ログイン';

  @override
  String get signInIntro =>
      '事務所に登録してもらったメールアドレスでログインします。確認コードをメールでお送りします。パスワードは要りません。';

  @override
  String signInCodeIntro(String email) {
    return '$email がBuspilotのアカウントなら、確認コードを送りました。ここに入力してください。';
  }

  @override
  String get emailLabel => 'メールアドレス';

  @override
  String get sendCodeButton => 'コードを送る';

  @override
  String get codeLabel => 'メールの確認コード';

  @override
  String get signInButton => 'ログイン';

  @override
  String get otherEmailButton => '別のメールアドレスを使う';

  @override
  String get appReviewMenu => 'アプリ審査用のログイン';

  @override
  String get appReviewLink => 'アプリストアの審査担当者用（運転手の方は使いません）';

  @override
  String get appReviewIntro =>
      'アプリストアの審査専用です。審査の説明にあるデモ用アカウントでログインします。通常は、メールで届く確認コードでログインします。';

  @override
  String get appReviewRateLimited => '1 分ほど待ってから、もう一度お試しください。';

  @override
  String get passwordLabel => 'パスワード';

  @override
  String get appReviewWrong => 'メールアドレスかパスワードが違います。ご確認のうえ、もう一度お試しください。';

  @override
  String get signOutMenu => 'ログアウト';

  @override
  String get myNameMenu => 'あなたの名前';

  @override
  String get nameAskTitle => 'あなたの名前を入力してください';

  @override
  String get nameAskBody => '事務所のスタッフ一覧や乗務記録に表示されます。あとから、メニューの「あなたの名前」で変えられます。';

  @override
  String get nameEditBody => '事務所のスタッフ一覧や乗務記録に表示されます。';

  @override
  String get nameField => '名前';

  @override
  String get nameHint => '例：山田 太郎';

  @override
  String get nameLater => 'あとで';

  @override
  String get nameTooLong => '60文字までにしてください。';

  @override
  String get nameSaveFailed => '名前を保存できませんでした。電波のよいところで、もう一度お試しください。';

  @override
  String get nameRefused => '使えない文字が入っています。入力内容を確認してください。';

  @override
  String get greetingMorning => 'おはようございます';

  @override
  String get greetingDay => 'こんにちは';

  @override
  String get greetingEvening => 'こんばんは';

  @override
  String greetingName(String greeting, String name) {
    return '$greeting、$nameさん';
  }

  @override
  String get todayPlan => '今日の予定';

  @override
  String get planNoVehicle => '車両がまだ決まっていません。下から選んでください。';

  @override
  String get pickVehicle => '車両を選ぶ';

  @override
  String get otherVehicle => '別の車両';

  @override
  String startShiftOn(String vehicle) {
    return '$vehicleで運行を始める';
  }

  @override
  String get lastDriven => '前回';

  @override
  String get vehicleHasTracker => '車載の位置送信機あり';

  @override
  String get noVehicles => '担当の車両がまだありません。事務所で追加できます。下から添乗員として加わることもできます。';

  @override
  String get joinTitle => '添乗員';

  @override
  String get joinBody => '運転手のバスに添乗員として加わります。この端末から位置は共有しません。';

  @override
  String get joinButton => '運転手のバスに加わる';

  @override
  String get joinScanTitle => '運転手のコードを読み取る';

  @override
  String get joinScanHint => '運転手の端末で「添乗員を追加する」を開いてもらい、表示されたコードを読み取ってください。';

  @override
  String get joinNotJoinCode => 'このコードは使えません。運転手に「添乗員を追加する」を開いてもらってください。';

  @override
  String get joinPickBody => '乗っているバスを選んでください。';

  @override
  String joinDriver(String name) {
    return '運転手：$name';
  }

  @override
  String get joinNone => 'いま加われるバスはありません。';

  @override
  String get joinMissing =>
      '乗っているバスが見つからないときは、画面を下に引いて一覧を更新するか、運転手の端末のコードを読み取ってください。';

  @override
  String joinConfirmTitle(String vehicle) {
    return '$vehicleに加わりますか？';
  }

  @override
  String get joinConfirmBody => '添乗員として加わります。運転手は変わりません。加わったことは運転手にも表示されます。';

  @override
  String get joinConfirmButton => '加わる';

  @override
  String get joinShiftEnded => 'この運行はもう終わっています。';

  @override
  String get joinNeedsCode => 'このバスに加わるには、運転手の端末のコードを読み取ってください。';

  @override
  String get permissionsNeededForShift => '開始するには、この端末で位置情報を使えるようにしてください。';

  @override
  String get takeoverTitle => 'この車両は運行中です';

  @override
  String takeoverBody(String vehicle, String driver, String time) {
    return '$vehicleは$timeから$driverが運行中です。引き継ぎますか？';
  }

  @override
  String takeoverPhoneBody(String vehicle, String driver, String time) {
    return 'この端末では、$driverの$vehicleの運行が$timeから続いています。その運行を終えて始めますか？';
  }

  @override
  String get takeoverButton => '引き継ぐ';

  @override
  String get startBlockedTitle => '事務所に連絡してください';

  @override
  String get startBlockedBody =>
      '点検ありがとうございました。出発の前に、事務所が一緒に確認します。事務所に電話してください。事務所がこのあとの流れを案内します。';

  @override
  String get checklistTitle => '点検';

  @override
  String get alcoholTitleBefore => '運転前のチェック';

  @override
  String get alcoholTitleAfter => '運転後のチェック';

  @override
  String get checklistSend => '送信';

  @override
  String get checklistAnswerAll => '「（任意）」以外の項目にすべて答えると、送信できます。';

  @override
  String get checklistOptional => '（任意）';

  @override
  String get checklistNumberHint => '数値';

  @override
  String get checklistPhotoTake => '写真を撮る';

  @override
  String get checklistPhotoTakeMore => 'もう1枚撮る';

  @override
  String get checklistPhotoNone => '今回は写真なし';

  @override
  String get checklistPhotoRemove => 'この写真を消す';

  @override
  String get checklistPhotoSends => '写真は自動で送られます。電波がないときは、あとで送られます。';

  @override
  String get checklistPhotoNoCamera => 'この画面では写真を撮れません。写真がなくても送信できます。';

  @override
  String get photosWaiting => '点検の写真は、電波のあるときに自動で送られます。何もしなくて大丈夫です。';

  @override
  String get photoHint => '点検するところを写してください。人の顔が入らないようにお願いします。';

  @override
  String get photoShutter => '撮影';

  @override
  String get photoPreparing => '写真を準備しています…';

  @override
  String get photoUse => 'この写真を使う';

  @override
  String get photoAgain => '撮り直す';

  @override
  String get photoDenied => 'カメラの使用が許可されていません。端末の設定で許可できます。写真がなくても点検は送信できます。';

  @override
  String get photoUnavailable => '今はカメラを使えません。写真がなくても点検は送信できます。';

  @override
  String get photoSettings => '端末の設定を開く';

  @override
  String get photoBack => '点検に戻る';

  @override
  String photoNumber(int number) {
    return '写真 $number';
  }

  @override
  String get checklistItemFails => '記録しました。この回答は事務所でも確認します。';

  @override
  String get checklistItemBlocks => '記録しました。この回答の場合、出発の前に事務所からお話があります。';

  @override
  String get checklistFailedNote =>
      '送信しました。事務所で確認が必要な回答があります。必要なときは事務所から連絡します。';

  @override
  String get checklistSent => '点検を送信しました。';

  @override
  String get answerYes => 'はい';

  @override
  String get answerNo => 'いいえ';

  @override
  String get shiftTitle => '運行中';

  @override
  String get shiftRoleDriver => '運転手';

  @override
  String get shiftRoleAssistant => '添乗員';

  @override
  String shiftSince(String time) {
    return '$timeから';
  }

  @override
  String get shiftTrackingOn => 'この端末から車両の位置を共有しています。';

  @override
  String get shiftTrackingRough =>
      '車両の位置が、今はおおまかにしかわかりません。利用者には、実際と違う場所に見えることがあります。運行はそのまま続けてください。';

  @override
  String get shiftTrackingFailed => 'まだ車両の位置を共有できていません。「設定する」を押して許可してください。';

  @override
  String get shiftTrackingCar => '車からの位置を共有しています。';

  @override
  String get shiftTrackingCarSilent => '今は車から位置が届いていません。届けば、また自動で共有します。';

  @override
  String get shiftTrackedByOtherPhone => '運転手の端末が車両の位置を共有しています。';

  @override
  String get shiftNoTracking => 'この車両は車載の機器で位置を共有しています。この端末からは共有しません。';

  @override
  String get beforeTripButton => '運行前の点検';

  @override
  String get noBeforeTripChecklists => 'この車両の運行前の点検はありません。';

  @override
  String get joinCodeButton => '添乗員を追加する';

  @override
  String get joinCodeHint => '添乗員にこのコードを見せてください。';

  @override
  String get joinCodeTitle => '添乗員を追加する';

  @override
  String get joinCodeBody =>
      '添乗員はBuspilot Crewで「運転手のバスに加わる」を開き、このコードを読み取ります。添乗員の端末からはバスの位置を共有しません。';

  @override
  String get assistantsTitle => '添乗員';

  @override
  String assistantsCount(int count) {
    return '添乗員：$count人';
  }

  @override
  String get assistantsSeparator => '、';

  @override
  String get assistantsNone => 'いま、この運行に添乗員はいません。';

  @override
  String get assistantRemove => '外す';

  @override
  String assistantRemoveTitle(String name) {
    return '$nameをこの運行から外しますか？';
  }

  @override
  String get assistantRemoveBody => 'もう一度加わるには、あなたの端末のコードが必要です。';

  @override
  String shiftNoLongerOn(String vehicle) {
    return '$vehicleの運行から外れました。';
  }

  @override
  String get endShiftButton => '運行を終える';

  @override
  String get leaveShiftButton => '添乗を終える';

  @override
  String get endShiftConfirmTitle => '運行を終えますか？';

  @override
  String get endShiftConfirmBody => 'このあと終業時の点検をします。その後、この端末は位置の共有をやめます。';

  @override
  String get leaveShiftConfirmTitle => '添乗を終えますか？';

  @override
  String get leaveShiftConfirmBody => '運転手の運行はそのまま続きます。';

  @override
  String shiftEndedAutomatically(String vehicle, String time) {
    return '$vehicleの運行は$timeに自動で終了しました。この端末からの位置の共有も止まっています。';
  }

  @override
  String shiftEndedTakeover(String vehicle, String time) {
    return '$vehicleの運行は$timeに引き継がれました。この端末からの位置の共有も止まっています。';
  }

  @override
  String shiftEndedElsewhere(String vehicle, String time) {
    return '$vehicleの運行は$timeに終了しました。この端末からの位置の共有も止まっています。';
  }

  @override
  String get errNetwork => '今はつながりません。電波の状態を確かめて、もう一度お試しください。';

  @override
  String get errInvalidCode => 'このコードは使えませんでした。新しいコードを送って、もう一度お試しください。';

  @override
  String get errRateLimited => '1 分ほど待ってから、もう一度コードを送ってください。';

  @override
  String get captchaHint => 'ロボットではないことを確かめるため、チェックを入れてください。';

  @override
  String get errCaptchaFailed => '確認がうまくいきませんでした。もう一度ボタンを押してください。';

  @override
  String get errCaptchaNotSetUp =>
      'このままではログインできません。アプリを最新版に更新するか、事務所に確認してください。';

  @override
  String get errCarScreenSignIn => 'この画面では、まだメールのコードでログインできません。事務所に確認してください。';

  @override
  String get errSignedOut => 'もう一度ログインしてください。';

  @override
  String get errNotAllowed => 'まだ使えるように設定されていません。事務所に確認してください。';

  @override
  String get errVehicleInactive => 'この車両は今は使われていません。別の車両を選ぶか、事務所に確認してください。';

  @override
  String get errDeviceRefused => 'この端末は、まだこの車両で使えません。事務所に確認してください。';

  @override
  String get joinCodeOld =>
      'このコードはもう使えません。まだバスに乗っているときは、運転手にもう一度コードを表示してもらってください。';

  @override
  String get errTryAgain => 'もう一度お試しください。';

  @override
  String get errServer => 'うまくいきませんでした。少し待ってからもう一度お試しください。続くときは事務所に連絡してください。';

  @override
  String get errServerBusy => 'Buspilotに接続できません。少し待ってからもう一度お試しください。';

  @override
  String get errAnswerTooLong => '長すぎる回答があります。短くしてから、もう一度「送信」を押してください。';

  @override
  String get errLimitToday => '今日はこれ以上保存できません。事務所に伝えてください。';

  @override
  String get errLimitReached => 'これ以上は保存できません。事務所に伝えてください。';

  @override
  String get endShiftConfirmBodyNoTracking => 'このあと終業時の点検をします。';

  @override
  String get checklistWhileStopped => '車両を止めてから入力してください。';

  @override
  String get checklistChanged => '事務所がこの点検の内容を変えました。もう一度答えてください。';

  @override
  String get alcoholYes => 'はい、そのとおりです';

  @override
  String get alcoholNo => 'いいえ、ちがいます';

  @override
  String get alcoholAddReading => '検知器の測定値を入れる（任意）';

  @override
  String get alcoholNotedTitle => '記録しました';

  @override
  String get alcoholNotedNo => '今は乗務を開始できません。事務所に連絡してください。事務所がこのあとの流れを案内します。';

  @override
  String get alcoholNotedReading =>
      '測定値が0.00より大きいため、今は乗務を開始できません。事務所に連絡してください。事務所がこのあとの流れを案内します。';

  @override
  String get alcoholNotedFull =>
      'この回答では、今は乗務を開始できません。事務所に連絡してください。事務所がこのあとの流れを案内します。';

  @override
  String get alcoholAnswerAgain => '間違えた場合は、もう一度答える';

  @override
  String get alcoholRecordDriver => '運転者';

  @override
  String get alcoholRecordVehicle => '車両';

  @override
  String get alcoholRecordTime => '日時';

  @override
  String get checklistCheckNumber => '数字を確認してください（例: 0.00）。';

  @override
  String get alcoholNoConfirmSend => '「いいえ」で送る';

  @override
  String get alcoholNoConfirmBody => 'この回答は記録に残り、事務所が確認します。';

  @override
  String get alcoholNoConfirmTitle => '「いいえ」で送りますか？';

  @override
  String get alcoholPrefilled => '前回と同じ内容です。違うときは変えてください。';

  @override
  String get startBlockedAnswerAgain => '間違えて「いいえ」と答えたときは、もう一度答える';

  @override
  String personName(String name) {
    return '$nameさん';
  }

  @override
  String get setUpAgainConfirmTitle => 'この端末を設定し直しますか？';

  @override
  String get setUpAgainConfirmBody => '設定し直すまで、この端末からの位置の共有は止まります。';

  @override
  String notStaffBodyNoName(String email) {
    return '$email は、まだこの事業者で使えるように設定されていません。事務所に招待を頼むか、ログアウトして別のアカウントを使ってください。';
  }

  @override
  String get fixedErrShiftCode =>
      'これはスタッフがログインして使う端末用のコードです。このバスのコードを読み取ってください。';

  @override
  String get fixedScanTitle => 'バスのコード';

  @override
  String get fixedScanHint => 'Buspilot Officeに出ている、このバスのコードにカメラを向けてください。';

  @override
  String get fixedShiftCodeTitle => 'これはログインして使う端末用のコードです';

  @override
  String get fixedShiftCodeBody =>
      'バスに置いておく端末には、Buspilot Officeの「車両」で、そのバスの QR コードのボタンを押してください。出てきたコードを読み取ります。';

  @override
  String get fixedShiftCodeUseSignIn => 'ログインして使う設定にする';

  @override
  String get fixedTitle => 'バスに置いておく端末';

  @override
  String get fixedIntro => 'いつも同じバスに置いておく端末です。ログインしなくても、この端末がバスの位置を共有します。';

  @override
  String get fixedHowTo =>
      '事務所のパソコンでBuspilot Officeを開き、「車両」でこのバスの QR コードのボタンを押してください。出てきたコードを読み取ります。';

  @override
  String get fixedScanButton => '事務所のコードを読み取る';

  @override
  String get fixedAdvancedTitle => '詳しい設定（Buspilotチーム向け）';

  @override
  String get fixedAdvancedBody => '設定画面で、アドレスと ID を手で入力します。コードがないときだけ使います。';

  @override
  String get fixedManualButton => '手で入力する';

  @override
  String get fixedDoneTitle => '設定できました';

  @override
  String fixedDoneBody(String vehicle) {
    return 'この端末は $vehicle の端末になりました。';
  }

  @override
  String get fixedDoneBodyNoName => 'この端末はバスの端末になりました。';

  @override
  String get fixedDoneNext => 'バスに置いて、「送信を開始」を押してください。';

  @override
  String fixedThisPhone(String vehicle) {
    return '$vehicle の端末です';
  }

  @override
  String get fixedMissingTitle => 'バスの設定が見つかりません';

  @override
  String get fixedMissingBody => '事務所のコードをもう一度読み取ってください。';

  @override
  String get fixedScanShort => '読み取る';

  @override
  String get fixedUpdateBody =>
      '事務所でこのバスのコードを出してもらい、もう一度読み取ってください。それまでも位置は今まで通り共有されます。';

  @override
  String get settingsFixFields => '入っていない項目か、合っていない項目があります。赤い文字の所を確認してください。';

  @override
  String get settingsUnsavedTitle => '変更を保存しますか？';

  @override
  String get settingsUnsavedBody => 'まだ保存していない変更があります。';

  @override
  String get settingsDiscardButton => '保存しない';

  @override
  String get settingsScanAgain => '入っていません。事務所のコードをもう一度読み取ってください。';

  @override
  String get fixedDoneSending => '新しい設定で、そのまま位置を共有しています。';

  @override
  String get fixedScanAgainShort => '読み取り直す';

  @override
  String get settingsSaveFailed => '設定を保存できませんでした。もう一度お試しください。';

  @override
  String get checkTitle => '端末の確認';

  @override
  String get checkLocation => '位置情報';

  @override
  String get checkConnection => '通信';

  @override
  String get checkBattery => '電池';

  @override
  String get checkReceived => 'Buspilotにバスの位置が届く';

  @override
  String get checkTrip => '今日の便';

  @override
  String checkTripToday(String name) {
    return '今日: $name';
  }

  @override
  String checkTripTodayAt(String name, String time) {
    return '今日: $name（$time）';
  }

  @override
  String get checkRiders => '利用者からバスが見える';

  @override
  String get checkFixLocation => 'Buspilotが位置情報を「常に」使えるように許可してください。';

  @override
  String get checkFixConnection => '通信できません。電波の届く場所に移動するか、モバイルデータをオンにしてください。';

  @override
  String get checkFixBatteryLow => '端末を充電してください。';

  @override
  String get checkFixBatteryBackground => '画面を閉じてもBuspilotが動き続けるように許可してください。';

  @override
  String get checkFixNotReceived => 'バスの位置が届いていません。もう一度確認するか、事務所に電話してください。';

  @override
  String get checkFixBusPhone => 'バスの位置がまだ届いていません。運転手か事務所に伝えてください。';

  @override
  String get checkFixNoTrip => '今はこのバスの便が予定されていません。利用者にお知らせは届きません。';

  @override
  String get checkFixNoTripLeft => '今日のこのバスの便は終わっています。利用者にお知らせは届きません。';

  @override
  String get checkFixOtherVehicles => '今日の便はほかのバスに割り当てられています。違う場合は事務所に伝えてください。';

  @override
  String get checkFixRiders => '利用者からこの便が見えません。事務所に伝えてください。';

  @override
  String get checkOpenSettings => '設定を開く';

  @override
  String get checkAllow => '許可する';

  @override
  String get checkAllSet => '準備ができました。利用者からバスが見えています。';

  @override
  String get checkAllSetShort => '準備ができました。';

  @override
  String checkThingsToFix(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '確認することが$countつあります',
    );
    return '$_temp0';
  }

  @override
  String get checkRunning => '確認しています…';

  @override
  String get checkOnTrip => '運行中です。バスが止まっているときに、もう一度確認してください。';

  @override
  String get checkDone => '完了';

  @override
  String get checkAgain => 'もう一度確認';

  @override
  String get checkStateOk => '問題なし';

  @override
  String get checkStateWarn => '確認が必要';

  @override
  String get checkRowTitle => '端末の確認';

  @override
  String get checkRowOk => '問題なし';

  @override
  String get checkRowWarn => '確認することがあります';

  @override
  String get checkRowHint => '位置情報、通信、利用者からバスが見えるか';

  @override
  String get checkFixService =>
      '今はBuspilotで確認できません。少し待ってもう一度確認するか、事務所に伝えてください。';

  @override
  String get roadTitle => '運行中';

  @override
  String get roadShiftDetails => 'シフトの詳細';

  @override
  String get roadOpen => '運行画面';

  @override
  String get roadOpenHint => '次の停留所と予定';

  @override
  String get roadNextStop => '次の停留所';

  @override
  String get roadNextStops => 'この先の停留所';

  @override
  String get roadAnyOrder => '順番は自由';

  @override
  String get roadAnyOrderAhead => '順番は決まっていません';

  @override
  String get roadWait => '発車まで待機';

  @override
  String get roadGo => '発車できます';

  @override
  String get roadLastStop => '終点';

  @override
  String get roadToFirstStop => '始発の停留所';

  @override
  String roadStopsLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'あと $count 停留所',
      zero: '残りの停留所はありません',
    );
    return '$_temp0';
  }

  @override
  String roadTo(String name) {
    return '$name 行き';
  }

  @override
  String roadStopNumber(int number) {
    return '停留所 $number';
  }

  @override
  String get roadRiders => '利用者からバスが見えています';

  @override
  String get roadPositionMissing => '位置情報が届いていません。\n停車中に事務所へ連絡してください。';

  @override
  String get roadOffRoute => 'いつもの道から外れています。利用者には最後の予想時刻が見えています。';

  @override
  String get roadOffline => '通信できません。\nつながると自動で更新されます。';

  @override
  String get shiftKeptOffline =>
      '通信できません。最後に読み込んだシフトを表示しています。\nつながると自動で更新されます。';

  @override
  String get checkInKeptOnly => '通信できません。この端末で前回読み込んだ内容を表示しています。';

  @override
  String get errStartNotSent => '運行の開始を送ったあとに使えます。運行はこのまま続けられます。';

  @override
  String get checkInKept =>
      '通信できません。この端末で前回読み込んだ内容を表示しています。\nいつもどおり運行を始められます。電波が戻ったら自動で送ります。';

  @override
  String get checkInNotLoaded =>
      '今は通信できません。担当の車両がまだこの端末にありません。\n電波が戻ると、ここに表示されます。';

  @override
  String get startNeedsSignal =>
      '今は通信できません。この車両の点検項目がまだこの端末にありません。電波が戻ると運行を始められます。';

  @override
  String get shiftStartWaiting => '運行を始めました。\n電波が戻ったら自動で送ります。';

  @override
  String get shiftStartRefused =>
      '事務所で確認が必要な運行の記録があります。記録はこの端末に保存しています。運行が終わったら、事務所に伝えてください。';

  @override
  String get shiftStartUndelivered => '電波のないときに始めた運行の記録を送れませんでした。事務所に伝えてください。';

  @override
  String get shiftEndWaiting => '運行を終えました。\n電波が戻ったら自動で送ります。';

  @override
  String get shiftLeaveWaiting => '添乗を終えました。\n電波が戻ったら自動で送ります。';

  @override
  String get endCheckUndelivered => '点検の記録を送れませんでした。事務所に伝えてください。';

  @override
  String get checklistFailedQueuedNote =>
      'この端末に保存しました。事務所で確認が必要な回答があります。電波が戻ると事務所に届きます。';

  @override
  String positionsKept(int n) {
    return '位置情報$n件を保存しています。電波が戻ったら自動で送ります。';
  }

  @override
  String get roadSignedOut => 'この画面は、今は更新されません。\n運行と位置情報はそのまま続きます。';

  @override
  String get shiftSignInLater =>
      'ログインが切れました。運行と位置情報はそのまま続きます。\n運行が終わったら、ログインしてください。';

  @override
  String get shiftBusScreenLater =>
      'この画面と事務所の接続が切れました。運行と位置情報はそのまま続きます。\n運行が終わったら、事務所に伝えてください。';

  @override
  String get signInStoppedTitle => '車両は止まっていますか？';

  @override
  String get signInStoppedBody => '止まっているときに、ログインしてください。運行が終わってからでも大丈夫です。';

  @override
  String get errOtherPersonsShift =>
      'この端末では、別の人の運行が続いています。「運行に戻る」からその運行を終えると、ログインできます。';

  @override
  String get signInBackToDrive => '運行に戻る';

  @override
  String get signInDriveGoesOn => 'ログインの手続き中も、運行と位置情報はそのまま続きます。';

  @override
  String get signInEndWaits => '運行の終了の記録をこの端末に保存しています。同じ人がログインすると、事務所に送られます。';

  @override
  String get roadOfflineFollowing => '通信できません。\n次の停留所は、この端末の位置情報をもとに表示しています。';

  @override
  String roadOfflineKept(String time) {
    return '通信できません。$time時点の表示です。\nつながると自動で更新されます。';
  }

  @override
  String roadStripLabel(int passed, int total) {
    return '$total 停留所のうち $passed 停留所を通過';
  }

  @override
  String roadStopsDone(int count) {
    return '$count 停留所 済み';
  }

  @override
  String roadMoreStops(int count) {
    return '…+$count';
  }

  @override
  String get roadDashLocationOk => '位置情報: 届いています';

  @override
  String get roadDashLocationWaiting => '位置情報: 待っています';

  @override
  String get roadDashConnectionOk => '通信: つながっています';

  @override
  String get roadDashConnectionWaiting => '通信: 待っています';

  @override
  String get roadDashRidersWaiting => '利用者からはまだ見えていません';

  @override
  String get roadDashOpenCheck => '端末の確認を開く';

  @override
  String get roadDashRidersUnknown => '利用者から見えるか: 確認中';

  @override
  String roadPlannedArrival(String time) {
    return '$time 着予定';
  }

  @override
  String roadDeparts(String time) {
    return '$time 発';
  }

  @override
  String get roadListDone => '発車済み';

  @override
  String get roadListPassed => '停車せずに通過';

  @override
  String get roadListHere => 'いま停車中';

  @override
  String get roadListOnTheWay => '走行中';

  @override
  String roadListOnTheWayTo(String name) {
    return '$name へ走行中';
  }

  @override
  String get roadViewDriving => '次の停留所';

  @override
  String get roadViewStops => 'すべての停留所';

  @override
  String get roadViewMap => '地図';

  @override
  String get roadMapNone => 'この便の地図はありません。';

  @override
  String get roadMapHeadingUp => '進行方向が上';

  @override
  String get roadMapNorthUp => '北が上';

  @override
  String get roadMapOverview => '立体（広め）';

  @override
  String get roadMapClose => '立体（近く）';

  @override
  String roadMapView(String view) {
    return '地図の見え方：$view。タップすると切り替わります。';
  }

  @override
  String otherBusTripsBody(String vehicle) {
    return '今日の便は$vehicleです。$vehicleで運転しますか？';
  }

  @override
  String otherBusPlanBody(String vehicle) {
    return '今日の予定は$vehicleです。$vehicleで運転しますか？';
  }

  @override
  String otherBusKeepNote(String vehicle) {
    return '予備の車両などで$vehicleを使うときは、そのままで大丈夫です。';
  }

  @override
  String otherBusDrive(String vehicle) {
    return '$vehicleで運転する';
  }

  @override
  String otherBusKeep(String vehicle) {
    return '$vehicleのままにする';
  }

  @override
  String get changeBusButton => '車両を変える';

  @override
  String get changeBusHint => '別の車両で運転するとき';

  @override
  String get changeBusTitle => '車両を変える';

  @override
  String get changeBusBody =>
      'これから運転する車両を選んでください。運行はそのまま続き、アルコールチェックもそのまま有効です。この車両の点検があるときは、このあと聞きます。';

  @override
  String get changeBusTodayTrips => '今日の便';

  @override
  String get changeBusNoOther => 'ほかに選べる車両がありません。';

  @override
  String changeBusDone(String vehicle) {
    return '$vehicleに変えました。';
  }

  @override
  String get permissionsNeededForChange =>
      'この車両の位置を共有するには、位置情報の許可が必要です。運行は今のまま続きます。';

  @override
  String get changeBlockedBody =>
      '点検ありがとうございます。車両を変える前に、事務所が内容を一緒に確認します。事務所に電話してください。このあとのことを案内します。';

  @override
  String get updateRequiredTitle => 'アプリの更新が必要です';

  @override
  String get updateRequiredBody => 'このバージョンは使えなくなりました。Play ストアでアプリを更新してください。';

  @override
  String get updateRequiredButton => 'Play ストアを開く';

  @override
  String get updateRequiredHelp => '更新できないときは、事務所に確認してください。';

  @override
  String get updateStoreNotOpened =>
      'Play ストアを開けませんでした。ホーム画面から Play ストアを開き、「Buspilot Crew」を検索してください。';

  @override
  String get updateAvailableBody => 'アプリの新しいバージョンがあります。都合のよいときに更新してください。';

  @override
  String get updateAvailableButton => '更新する';

  @override
  String get whatsNewMenu => '更新情報';

  @override
  String get whatsNewNewer => '新しいバージョンがあります';

  @override
  String get whatsNewNotOpened => 'ページを開けませんでした。あとでもう一度お試しください。';

  @override
  String get bookingToday => '本日の予約';

  @override
  String get bookingNoVehicleName => '車両';

  @override
  String get bookingKept => 'この端末で前回読み込んだ予約です。その後に変わっているかもしれません。';

  @override
  String get bookingNotYourVehicle =>
      'この車両はまだあなたの車両に入っていないため、ここから運行を始められません。事務所に伝えるか、下から別の車両を選んでください。';

  @override
  String get bookingLogAdd => '運行後の記録をつける（任意）';

  @override
  String get bookingLogDone => '運行後の記録をつけました';

  @override
  String get bookingLogEdit => '記録を直す';

  @override
  String get bookingLogTitle => '運行後の記録';

  @override
  String get bookingLogIntro => 'どれも任意です。わかるものだけ入れてください。';

  @override
  String get bookingLogKm => '走行距離';

  @override
  String get bookingLogFuel => '給油量';

  @override
  String get bookingLogNotes => 'メモ';

  @override
  String get bookingLogNotesExample => '例：左のミラーに傷';

  @override
  String get bookingLogSave => '記録を保存';

  @override
  String get bookingLogSkip => 'あとで';

  @override
  String get bookingLogSaved => '記録を保存しました';

  @override
  String get bookingLogNumberInvalid =>
      '0 以上の数を、小数点以下 1 桁までで入れてください（走行距離は 100,000 km、給油量は 10,000 L まで）。';

  @override
  String get bookingLogRefused => 'この予約にはまだ記録できません（始まる前か、取り消し済みです）。';

  @override
  String get bookingLogNotAllowed => '記録できるのは、この予約の運転手と予約の担当の人です。';

  @override
  String get bookingLogNotesTooLong => 'メモが長すぎます。少し短くしてください。';

  @override
  String get endTripButton => 'この便を終える';

  @override
  String get endTripHintPlanned => '出発前：この便は運休になります';

  @override
  String get endTripHintActive => '今いる場所で運行を終えます';

  @override
  String get endTripTitlePlanned => 'この便を運休にしますか？';

  @override
  String get endTripTitleActive => 'この便の運行をここで終えますか？';

  @override
  String get endTripBody => 'この便を待っている乗客に、バスが来ないことをお知らせします。';

  @override
  String get endTripReason => '理由（任意）';

  @override
  String get endTripReasonBreakdown => '故障';

  @override
  String get endTripReasonAccident => '事故';

  @override
  String get endTripReasonRoadClosed => '通行止め';

  @override
  String get endTripReasonOther => 'その他';

  @override
  String get endTripBack => '戻る';

  @override
  String get endTripConfirmPlanned => '運休にする';

  @override
  String get endTripConfirmActive => 'ここで終える';

  @override
  String get endTripDoneCancelled => 'この便は運休になりました。待っている乗客にお知らせします。';

  @override
  String get endTripDoneEnded => 'この便の運行をここで終えました。待っている乗客にお知らせします。';

  @override
  String get endTripDoneCompleted => 'この便の運行は完了しました。';

  @override
  String get endTripAlreadyEnded => 'この便はすでに終わっています。';

  @override
  String get endTripNotAllowed => 'この便は事務所で終えます。事務所に連絡してください。';

  @override
  String get roadMenuWhenStopped => 'バスが止まってから使えます。';

  @override
  String get roadOpenMaps => 'Google マップで道案内';

  @override
  String get roadMapsTitle => 'Google マップを開きますか？';

  @override
  String roadMapsBody(String destination) {
    return '$destination までの道を Google マップが案内します。この便の経路は知らないので、別の道を通ることがあります。バスの位置はこれまでどおり送られます。戻るときは、Buspilot Crewをもう一度開いてください。\n\nGoogle マップは乗用車向けの道を案内します。大きなバスでは、高さや幅の制限に気をつけてください。';
  }

  @override
  String get roadMapsOpen => 'Google マップを開く';

  @override
  String get roadMapsFailed => 'Google マップを開けませんでした。';

  @override
  String get roadMapsLastStop => '終点';

  @override
  String get endTripChanged => 'この便の状況が変わりました。もう一度確かめてください。';

  @override
  String get busScreenSetupSectionTitle => 'バスに置く画面';

  @override
  String get busScreenSetupSectionBody =>
      '1 台のバスに置くタブレットや、車の画面で使います。乗務する人は、ログインせずに自分の名前をタップして乗務を始めます。Buspilot Officeでバスごとに作るコードが必要です。';

  @override
  String get busScreenSetupButton => 'バス用画面として使う';

  @override
  String get busScreenSetupTitle => 'バス用画面';

  @override
  String get busScreenSetupBody =>
      'Buspilot Officeに表示された、このバスの画面用のコードを入力してください。コードは 30 分間、1 回だけ使えます。';

  @override
  String get busScreenCodeLabel => 'コード';

  @override
  String get busScreenConnectButton => 'つなぐ';

  @override
  String get busScreenConnecting => 'つないでいます…';

  @override
  String get busScreenCodeInvalid =>
      'このコードは使えません。入力を確かめるか、Buspilot Officeで新しいコードを作ってください。';

  @override
  String get busScreenCodeOffline => 'インターネットにつながっていません。接続を確かめてから、もう一度お試しください。';

  @override
  String get busScreenCodeFailed =>
      '画面をつなげませんでした。Buspilot Officeで新しいコードを作って、もう一度お試しください。';

  @override
  String get busScreenPickName => '乗務する人は、自分の名前をタップしてください。';

  @override
  String get busScreenNoName => '名前なし';

  @override
  String get busScreenAssistantOwnPhone =>
      'この乗務には同乗者として参加しています。ご自分のスマートフォンを使ってください。';

  @override
  String busScreenPlanned(String start, String end) {
    return '予定 $start〜$end';
  }

  @override
  String get busScreenNoCrew =>
      '今日このバスに乗務する人がいません。事務所がBuspilot Officeでこのバスの乗務員か今日の予定を登録すると、ここに名前が出ます。';

  @override
  String get busScreenNotOnList =>
      'この名前は今日の一覧にありません。もう一度名前をタップするか、事務所に確認してください。';

  @override
  String busScreenShiftOpen(String name) {
    return '$name さんがこのバスで乗務中です。';
  }

  @override
  String get busScreenShiftOpenNoName => 'このバスで乗務中の人がいます。';

  @override
  String get busScreenInactive =>
      'このバスはBuspilot Officeで使わない設定になっています。事務所が使う設定に戻すと、乗務を始められます。';

  @override
  String get busScreenDisconnected =>
      'この画面はバスにつながっていません。もう一度使うときは、Buspilot Officeで新しいコードを作り、設定し直してください。';

  @override
  String get busScreenOtherPerson => '名前の一覧に戻る';

  @override
  String get settingsLockedNote =>
      '位置情報の送信先とIDは事務所が設定します。IDは最後の部分だけ表示し、トークンは表示しません。';

  @override
  String get settingsUnlockLongPress => '表示・変更（長押し）';

  @override
  String get settingsUnlockHint => '長押しで表示します。';

  @override
  String get settingsUnlockTitle => 'IDとトークンを表示しますか？';

  @override
  String get settingsUnlockBody =>
      'これがあると、このバスの位置情報を送れます。事務所から頼まれたときだけ表示してください。変更すると、位置情報が届かなくなることがあります。';

  @override
  String get settingsUnlockButton => '表示する';

  @override
  String get cardSignIn => 'スタッフカードでログイン';

  @override
  String get emailSignIn => 'メールでログイン';

  @override
  String get cardScanHint => 'カードの QR コードをカメラに写してください。';

  @override
  String get scanLightOn => 'ライトをつける';

  @override
  String get scanLightOff => 'ライトを消す';

  @override
  String get cardPin => '暗証番号（4 けた）を入力してください。';

  @override
  String get cardStartCode => '事務所でもらった開始コードを入力してください。';

  @override
  String get cardNewPin => 'これから使う暗証番号を 4 けたで決めてください。';

  @override
  String get cardNewPinAgain => '同じ暗証番号をもう一度入力してください。';

  @override
  String get cardWorking => '確認しています…';

  @override
  String cardTyped(int typed, int length) {
    return '$length けたのうち $typed けた入力しました';
  }

  @override
  String get cardDeleteDigit => '1 文字消す';

  @override
  String get cardNoSignal => '電波がつながるとログインできます。このまま少しお待ちください。';

  @override
  String get cardNoSignalEnded => '電波がつながりませんでした。つながるところで、もう一度カードを写してください。';

  @override
  String get cardNotACard => 'スタッフカードの QR コードではないようです。カードを確かめて、もう一度写してください。';

  @override
  String get cardWrongPin => '暗証番号がちがうようです。もう一度入力してください。';

  @override
  String cardWait(int minutes) {
    return '$minutes 分ほどおいて、もう一度お試しください。お急ぎのときは事務所に連絡してください。';
  }

  @override
  String get cardLocked => 'このカードは今使えません。事務所で開始コードをもらってください。';

  @override
  String get cardWrongStartCode => '開始コードがちがうようです。もう一度入力してください。';

  @override
  String get cardStartCodeEnded => 'この開始コードは使えなくなりました。事務所で新しいコードをもらってください。';

  @override
  String get cardPinTooEasy =>
      '別の番号にしてください。1111、1234、4747 のような番号や、1985 のような年は使えません。';

  @override
  String get cardPinsDiffer => '2 回の番号がちがうようです。もう一度決めてください。';

  @override
  String get cardNotValid => 'このカードは使えません。事務所に確認してください。';

  @override
  String get cardUseEmail => 'カードは今使えません。メールでログインできます。';

  @override
  String get cardBusy => 'ただいま混み合っています。少しおいて、もう一度お試しください。';

  @override
  String get cardOnceMore => '確認がとれませんでした。もう一度入力してください。';

  @override
  String get cardPhoneNotRegistered => 'この端末ではカードを使えません。メールでログインしてください。';

  @override
  String get changePinMenu => '暗証番号を変更';

  @override
  String get pinChangeIntro => 'はじめにスタッフカードを写します。次に、今の暗証番号を入力してから、新しい番号を決めます。';

  @override
  String get pinChangeScan => 'カードを写す';

  @override
  String get pinChangeOld => '今の暗証番号（4 けた）を入力してください。';

  @override
  String get pinChangeDone =>
      '暗証番号を変えました。これからは新しい番号でログインしてください。ほかの端末にカードでログインしていた場合、そちらはログアウトされます。';

  @override
  String get pinChangeNoSignal => '電波がつながると変更できます。このまま少しお待ちください。';

  @override
  String get pinChangeUnknown =>
      '暗証番号が変わったか確認できませんでした。次にログインするときは、先に新しい番号を入力し、ちがうようなら前の番号を入力してください。';

  @override
  String get pinChangeNoPinYet =>
      'このカードには、まだ暗証番号がありません。先にカードと事務所でもらった開始コードでログインすると、番号を決められます。';

  @override
  String get pinChangePhoneNotRegistered => 'この端末ではカードを使えません。事務所に確認してください。';

  @override
  String get signedOutIdle => '運行が始まらなかったので、ログアウトしました。';

  @override
  String get sharedPhoneRegistering => 'この端末を登録しています…';

  @override
  String sharedPhoneRegistered(String name) {
    return 'この端末を「$name」として登録しました。';
  }

  @override
  String get sharedPhoneCodeEnded =>
      'このコードはもう使えません。事務所で新しいコードを表示してもらい、読み取ってください。';

  @override
  String get sharedPhoneNewCodeNeeded =>
      'このあとこの端末でスタッフカードを使うには、事務所の新しい QR コードが必要です。';

  @override
  String get personalPhoneConfirmTitle => '個人の端末に変えますか？';

  @override
  String get personalPhoneConfirmButton => '変える';

  @override
  String get noticesTitle => '事務所からのお知らせ';

  @override
  String get noticesHint => '事務所からの連絡を読みます';

  @override
  String noticesNew(int count) {
    return '事務所から新しいお知らせが$count件あります。';
  }

  @override
  String get noticesRead => '読む';

  @override
  String get noticesEmpty => '今はお知らせがありません。';

  @override
  String get noticesNotLoaded => '今はお知らせを表示できません。電波が届くと表示されます。';

  @override
  String get noticeNew => '新着';

  @override
  String get noticeForYou => 'あなたへ';

  @override
  String get pushChannelName => 'お知らせと乗務の予定';

  @override
  String get myShiftsTitle => '自分の乗務予定';

  @override
  String get myShiftsHint => '2週間先までの乗務の予定です';

  @override
  String get myShiftsChanged => '乗務の予定が変わりました。';

  @override
  String get myShiftsChangedShort => '変わったところがあります';

  @override
  String myShiftsCount(int n) {
    return '変わった予定が$n件あります。印のついた予定をご確認ください。';
  }

  @override
  String get myShiftsNotNow => '今は予定を表示できません。あとでもう一度開いてください。';

  @override
  String get myShiftsShow => '見る';

  @override
  String get myShiftsEmpty => '2週間先まで、乗務の予定はありません。';

  @override
  String get myShiftsNotLoaded => '今は予定を表示できません。電波が届くと表示されます。';

  @override
  String get myShiftsMayBeOld => '今はつながりません。最後に読み込んだ予定を表示しています。';

  @override
  String get myShiftsNoBus => '車両はまだ決まっていません';

  @override
  String get myShiftNew => '新しい予定';

  @override
  String get myShiftChanged => '変更';

  @override
  String get myShiftCancelled => '取り消し';

  @override
  String myShiftBefore(String what) {
    return '変更前：$what';
  }

  @override
  String get listComma => '、';

  @override
  String get myShiftCancelledHint => 'この乗務はあなたの予定からなくなりました。';

  @override
  String get pushKindsTitle => '端末への通知';

  @override
  String get pushKindReminder => '乗務の前のお知らせ';

  @override
  String get pushKindPlan => '予定が変わったときのお知らせ';

  @override
  String get pushKindsHint =>
      '事務所からのお知らせはいつも届きます。この設定は、どの端末でログインしても同じです。事務所には表示されません。';

  @override
  String get noteTitle => '事務所へのメモ';

  @override
  String get noteRowHint => 'この運行であったことを書き残します';

  @override
  String get noteWhoReads => '事務所と、この運行の乗務員だけが読めます。';

  @override
  String get noteLabel => 'メモ';

  @override
  String get noteHint => '例：今日は学校で保護者のお迎えがありました';

  @override
  String get noteSend => '事務所に送る';

  @override
  String get noteSent => 'メモが事務所に届きました。';

  @override
  String get noteWaits => 'この端末に保存しました。電波が届くと送ります。';

  @override
  String get noteWaitingTag => 'まだ送っていません';

  @override
  String get noteWaitingLater => '事務所へのメモがこの端末に残っています。電波が届くと自動で送ります。操作はいりません。';

  @override
  String get noteUndelivered => '事務所へのメモが届きませんでした。必要なら事務所に連絡してください。';

  @override
  String get notesOfShift => 'この運行のメモ';

  @override
  String get notesNotLoaded => '送ったメモは、今は表示できません。';

  @override
  String get lateButton => '乗客に遅れを知らせる';

  @override
  String get lateHint => 'この便を待っている乗客にお知らせが届きます';

  @override
  String get lateMinutes => 'どのくらい遅れていますか？';

  @override
  String lateMinutesChoice(int minutes) {
    return '$minutes分';
  }

  @override
  String get lateReason => '理由';

  @override
  String get lateReasonTraffic => '道路の混雑';

  @override
  String get lateReasonWeather => '天候';

  @override
  String get lateReasonManyRiders => '乗客が多い';

  @override
  String get lateReasonOther => '理由を書かない';

  @override
  String get latePreview => '乗客に届く文';

  @override
  String get lateUndoHint => '送ってから20秒の間は、やめることができます。';

  @override
  String get lateSend => '送る';

  @override
  String lateWaits(int minutes) {
    return 'まもなく乗客にお知らせします：約$minutes分の遅れ';
  }

  @override
  String lateOut(String time, int minutes) {
    return '$timeに乗客にお知らせしました：約$minutes分の遅れ';
  }

  @override
  String get lateUndo => '送信をやめる';

  @override
  String get lateWithdraw => '取り消す';

  @override
  String get lateNotSent => '乗客には送っていません。';

  @override
  String get lateWithdrawn => 'お知らせを取り消しました。乗客にはもう表示されません。';

  @override
  String get lateSwitchedOff => 'ここでは、乗客へのお知らせは事務所が送ります。事務所に連絡してください。';

  @override
  String get messagesStoppedBody =>
      '今はアプリではわかりません。読んだり書いたりするのは、止まっているときにしてください。';

  @override
  String get messagesStoppedYes => '止まっています';

  @override
  String get lateNoAnswer => 'お知らせを送れなかったかもしれません。もう一度送ることができます。';

  @override
  String get signInNoteWaits =>
      '事務所へのメモをこの端末に保存しています。同じ人が7日以内にログインすると、事務所に送られます。';

  @override
  String get recordRow => '経路を記録する';

  @override
  String get recordRowHint => '地図に線を出すために、一度走ります';

  @override
  String get recordRowAfterTrip => '今の便が終わってから始められます。';

  @override
  String get recordTitle => '経路を記録する';

  @override
  String get recordListBody => '地図にまだ線がない経路です。どれを走りますか？';

  @override
  String get recordListEmpty => 'どの経路も、地図に線があります。記録するものはありません。';

  @override
  String get recordInReview => '走行済みです。事務所が線を確認しています。';

  @override
  String recordFromTo(String first, String last) {
    return '$firstから$lastまで';
  }

  @override
  String recordStartsOn(String date) {
    return '$dateからの新しい時刻表で使います。その前に走ってもかまいません。';
  }

  @override
  String get recordHow => '最初の停留所から最後の停留所まで、いつもの道を一度走ってください。';

  @override
  String get recordHowPace => 'いつもどおりの運転で大丈夫です。途中で止まったり待ったりしてもかまいません。';

  @override
  String get recordHowRiders => 'この走行は、利用者には表示されません。';

  @override
  String get recordHowSignal => '電波がないところでは、この端末が道のりを保存して、あとで送ります。';

  @override
  String get recordStart => '記録を始める';

  @override
  String get recordStartHint => '最初の停留所を出る前に押してください。';

  @override
  String recordHeading(String route) {
    return '経路の記録：$route';
  }

  @override
  String get recordHeadingOnly => '経路の記録';

  @override
  String get recordPlanned => '事務所が、このバスで経路の記録を予定しています。';

  @override
  String get recordPlannedOpen => 'やり方を見る';

  @override
  String get recordNoLonger => 'この経路は今は記録できません。事務所に確認してください。';

  @override
  String get recordNeedsSignal => '始めるときは電波が必要です。電波のあるところでもう一度試してください。';

  @override
  String get recordEnd => '記録を終える';

  @override
  String get recordEndHint => '最後の停留所に着いたとき、または途中でやめるとき';

  @override
  String get recordCancelHint => 'まだ記録は始まっていません';

  @override
  String get recordCancelRow => '今回は記録しない';

  @override
  String get recordEndTitle => 'ここで記録を終えますか？';

  @override
  String get recordEndBody => 'ここまで走った道が事務所に届きます。この経路は、いつでももう一度記録できます。';

  @override
  String get recordCancelTitle => '今回は記録をやめますか？';

  @override
  String get recordCancelBody => 'まだ何も記録していません。';

  @override
  String get recordCancelConfirm => '記録しない';

  @override
  String get recordCancelled => '記録を取りやめました。いつでももう一度始められます。';

  @override
  String get recordThanks => 'ありがとうございました。これから事務所が線を確認します。';

  @override
  String get recordSendingTitle => '走った道を送っています';

  @override
  String get recordSendingBody =>
      '今終えると、一部が届かないことがあります。このままでも、バスが最後の停留所を出ると、記録は自動で終わります。';

  @override
  String get recordSendingWait => '待つ';

  @override
  String get recordSendingAnyway => '今終える';

  @override
  String get recordBeginsByItself =>
      '記録は自動で始まります。今の時間に別の便の予定があるときは、その便のあとに始まります。';

  @override
  String get testDrivesTitle => '試走';

  @override
  String get testDrivesBody =>
      '好きな道を一度走って、停留所の場所を記録します。そのあと、同じ道を試走したり、自動で再生したりできます。記録はこの端末の中だけにあり、乗客や事務所には見えません。';

  @override
  String get testDriveRecord => '走行を記録する';

  @override
  String get testDriveBackToRecording => '記録に戻る';

  @override
  String get testDrivesRecorded => '記録した走行';

  @override
  String testDriveOf(String date) {
    return '$dateの走行';
  }

  @override
  String testDriveKm(String km) {
    return '$km km';
  }

  @override
  String testDriveStops(int count) {
    return '停留所 $countか所';
  }

  @override
  String testDriveMinutes(int count) {
    return '$count 分';
  }

  @override
  String get testDriveNeedsPosition => '端末の位置情報が必要です。許可して、オンにしてください。';

  @override
  String get testDriveRecording => '走行を記録中';

  @override
  String get testDriveNoticeText => '位置情報はこの端末の中だけで使います。';

  @override
  String get testDriveFirstLast => '最初と最後の停留所は、自動で入ります。';

  @override
  String get testDriveLocating => '位置を確認しています。屋外のほうが早く見つかります。';

  @override
  String get testDriveStopHere => 'ここが停留所';

  @override
  String get testDriveWhenStanding => 'バスが止まってから';

  @override
  String get testDriveStopMarked => '停留所を追加しました。';

  @override
  String get testDriveStopAlready => 'ここにはもう停留所があります。';

  @override
  String get testDriveFinish => '記録を終える';

  @override
  String get testDriveShortTitle => 'まだとても短い走行です';

  @override
  String get testDriveShortBody => '記録には200 m以上の走行が必要です。今終えると、残りません。';

  @override
  String get testDriveGoOn => '続ける';

  @override
  String get testDriveShortEnd => '残さずに終える';

  @override
  String get testDriveNotSaved => '保存できませんでした。もう一度お試しください。';

  @override
  String get testDriveAgain => 'この道を試走する';

  @override
  String get testDriveAgainHint => '最初の停留所を出ると始まります。';

  @override
  String get testDrivePlay => '再生する';

  @override
  String get testDrivePlayHint => '走らずに、画面を確かめたり見せたりできます。';

  @override
  String get testDriveStopNames => '停留所';

  @override
  String get testDriveRename => 'この走行の名前';

  @override
  String get testDriveDelete => 'この走行を削除';

  @override
  String get testDriveDeleteTitle => 'この走行を削除しますか？';

  @override
  String get testDriveDeleteBody => 'この端末の中だけにあり、元に戻せません。';

  @override
  String get testDriveOn => '試走中';

  @override
  String get testDriveOver => '試走中：終点に着きました';

  @override
  String get testDriveEnd => '試走を終える';

  @override
  String get carLoading => '準備しています';

  @override
  String get carNoShift => '勤務の開始前です';

  @override
  String get carNoShiftHint => '停車してから、スマホで始めてください。';

  @override
  String get carSendsOnly => '運行は表示されません';

  @override
  String get carSendsOnlyHint => 'このスマホは、バスの位置を送るだけです。';

  @override
  String get carNoTrip => 'いまは運行がありません';

  @override
  String get carNoTripHint => '時間になると、ここに表示されます。';

  @override
  String get carOffRoute => 'いつものルートの外です';

  @override
  String get carTurnLeft => '左折';

  @override
  String get carTurnRight => '右折';

  @override
  String get carTurnSharpLeft => '左手前へ曲がる';

  @override
  String get carTurnSharpRight => '右手前へ曲がる';

  @override
  String get carTurnAround => '折り返す';

  @override
  String get carPaused => '案内を止めています';

  @override
  String get carGoOn => '続ける';

  @override
  String get carAboutMap => '地図について';

  @override
  String get carChannel => '車の画面の運行案内';

  @override
  String get carWayBack => 'ルートへ戻る';

  @override
  String get carBack => 'ルートに戻りました';

  @override
  String get carBackHint => 'タップするとBuspilotの案内を続けます';

  @override
  String get carDemo => 'デモ走行';

  @override
  String get carDemoEnd => 'デモを終える';

  @override
  String get carDemoNotNow => '勤務中や試走中は、デモ走行を使えません。';

  @override
  String get carDemoNotYet => '準備しています。このあとデモ走行が始まります。';
}
