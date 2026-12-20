import Foundation

/// Tiny localisation layer: English strings are the keys, Arabic comes from the table below.
/// (A hand-rolled table rather than .strings files, so the language can be switched inside the
/// app regardless of the system language, and so the bundle needs no resources step.)
enum L {
    static var arabic: Bool { AppSettings.shared.arabic }

    /// Translates `key`, then fills each `%@` with the given arguments in order.
    static func t(_ key: String, _ args: String...) -> String {
        let template = arabic ? (ar[key] ?? key) : key
        guard !args.isEmpty else { return template }
        var result = "", remaining = args[...]
        var rest = template[...]
        while let range = rest.range(of: "%@"), let arg = remaining.first {
            result += rest[..<range.lowerBound] + arg
            rest = rest[range.upperBound...]
            remaining = remaining.dropFirst()
        }
        return result + rest
    }

    private static let arabicDigits: NumberFormatter = {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "ar@numbers=arab")
        f.usesGroupingSeparator = false
        return f
    }()

    /// A whole number in Western digits, or Arabic-Indic digits when the interface is Arabic.
    static func n(_ value: Int) -> String {
        arabic ? (arabicDigits.string(from: NSNumber(value: value)) ?? "\(value)") : "\(value)"
    }

    static let ar: [String: String] = [
        // Menu bar
        "Set location": "حدّد الموقع",
        "%@ iqamah in %@": "إقامة %@ بعد %@",
        "%@ iqamah %@": "إقامة %@ %@",
        "%@ now": "%@ الآن",
        "%@ %@ left": "%@ باقي %@",
        "%@ until %@": "%@ حتى %@",
        "%@ in %@": "%@ بعد %@",

        // Dropdown
        "(tomorrow)": "(غداً)",
        "Settings…": "الإعدادات…",
        "Quit": "إنهاء",
        "day streak": "يوم متتالٍ",
        "days streak": "أيام متتالية",
        "Days in a row with all five prayers ticked": "عدد الأيام المتتالية التي سُجّلت فيها الصلوات الخمس",
        "Iftar in": "الإفطار بعد",
        "Suhoor ends in": "ينتهي السحور بعد",
        "%@ prayed": "تمت صلاة %@",
        "%@ time ends in": "ينتهي وقت %@ بعد",
        "Mark as prayed": "تمت الصلاة",
        "Marked as prayed": "سُجّلت الصلاة",
        "in %@": "بعد %@",
        "now": "الآن",
        "Iqamah %@": "الإقامة %@",
        "Fasting today: %@": "صيام اليوم: %@",
        "Fasting tomorrow: %@": "صيام الغد: %@",
        "Monday": "الاثنين",
        "Thursday": "الخميس",
        "White day": "الأيام البيض",
        "Ishraq": "الإشراق",
        "Midnight": "منتصف الليل",
        "Last third of the night": "الثلث الأخير من الليل",
        "Qibla": "القبلة",
        "%@ from north": "%@ من الشمال",
        "Tasbih": "التسبيح",
        "%@ of 33": "%@ من ٣٣",
        "Reset the counter": "تصفير العدّاد",
        "Click to count": "انقر للعدّ",
        "Location needed": "الموقع مطلوب",
        "Location access is off for PrayerBar. Turn it on in System Settings → Privacy & Security → Location Services, or choose a city in Settings.":
            "خدمات الموقع متوقفة لـ PrayerBar. فعّلها من إعدادات النظام ← الخصوصية والأمن ← خدمات الموقع، أو اختر مدينة من الإعدادات.",
        "Waiting for your location. You can also choose a city in Settings.":
            "بانتظار تحديد موقعك. يمكنك أيضاً اختيار مدينة من الإعدادات.",

        // Settings: frame
        "Back": "رجوع",
        "Settings": "الإعدادات",
        "Menu bar": "شريط القوائم",
        "Colour, minutes before": "اللون، بالدقائق قبل الوقت",
        "Notifications and adhan": "الإشعارات والأذان",
        "Iqamah": "الإقامة",
        "Friday": "الجمعة",
        "Fasting reminders": "تذكير الصيام",
        "Language and format": "اللغة والتنسيق",
        "Location": "الموقع",
        "Calculation": "طريقة الحساب",
        "Dropdown": "القائمة المنسدلة",
        "Focus during prayer": "التركيز أثناء الصلاة",
        "Calendar": "التقويم",
        "General": "عام",

        // Settings: menu bar
        "Count down to": "العدّ التنازلي إلى",
        "Next prayer": "الصلاة القادمة",
        "End of current prayer": "نهاية وقت الصلاة الحالية",
        "Shows how long is left to pray the current prayer. Once you tick it as prayed, it goes back to the next prayer.":
            "يعرض الوقت المتبقي لأداء الصلاة الحالية. وبعد تسجيلها كمؤدّاة يعود إلى الصلاة القادمة.",
        "Isha ends at": "ينتهي وقت العشاء عند",
        "Fajr": "الفجر",
        "Show": "عرض",
        "Countdown": "العدّ التنازلي",
        "Time": "الوقت",
        "Compact (hide prayer name)": "مختصر (إخفاء اسم الصلاة)",
        "Pulse in the last minutes": "وميض في الدقائق الأخيرة",
        "Pulse from %@ min before": "الوميض قبل %@ د",
        "\"It's time\" state: off": "حالة «حان الوقت»: متوقفة",
        "Show \"now\" for %@ min": "عرض «الآن» لمدة %@ د",
        "Green from %@ min": "أخضر من %@ د",
        "Amber at %@ min": "برتقالي عند %@ د",
        "Red at %@ min": "أحمر عند %@ د",

        // Settings: notifications
        "Notify at prayer time": "إشعار عند دخول الوقت",
        "Tell me about alerts missed while asleep": "أخبرني بالتنبيهات الفائتة أثناء سكون الجهاز",
        "Reminder before: off": "التذكير المسبق: متوقف",
        "Reminder %@ min before": "تذكير قبل %@ د",
        "Play adhan audio at prayer time": "تشغيل الأذان عند دخول الوقت",
        "Adhan": "الأذان",
        "No file chosen": "لم يُختر ملف",
        "Fajr adhan": "أذان الفجر",
        "Same as above": "نفس الملف أعلاه",
        "No recording is bundled, so choose your own audio file. Click the menu bar item to stop playback.":
            "لا يتضمن التطبيق تسجيلاً للأذان، فاختر ملفاً صوتياً من عندك. انقر على عنصر شريط القوائم لإيقاف التشغيل.",
        "Send a test alert": "إرسال تنبيه تجريبي",
        "Remind me in 10 minutes": "ذكّرني بعد ١٠ دقائق",

        // Settings: iqamah
        "Show iqamah times": "عرض أوقات الإقامة",
        "Minutes after the adhan, or a fixed mosque time as HH:mm (24-hour). After the adhan the menu bar counts down to the iqamah.":
            "عدد الدقائق بعد الأذان، أو وقت ثابت للمسجد بصيغة HH:mm (٢٤ ساعة). بعد الأذان يعدّ شريط القوائم تنازلياً إلى الإقامة.",
        "off": "متوقف",
        "or HH:mm": "أو HH:mm",
        "Notify at iqamah": "إشعار عند الإقامة",

        // Settings: Friday and fasting
        "Show Dhuhr as Jumu'ah on Fridays": "عرض الظهر باسم الجمعة يوم الجمعة",
        "Extra Jumu'ah reminder: off": "تذكير إضافي للجمعة: متوقف",
        "Jumu'ah reminder %@ min before": "تذكير الجمعة قبل %@ د",
        "Mondays and Thursdays": "الاثنين والخميس",
        "White days (13th, 14th, 15th of the Hijri month)": "الأيام البيض (١٣ و١٤ و١٥ من الشهر الهجري)",
        "Reminds you the evening before, 20 minutes after Maghrib. Skips Ramadan, the Eids and the days of Tashreeq. Hijri dates follow the Umm al-Qura calendar and can differ from a local moon sighting by a day.":
            "يذكّرك في الليلة السابقة، بعد المغرب بعشرين دقيقة. يتجاوز رمضان والعيدين وأيام التشريق. التواريخ الهجرية حسب تقويم أم القرى وقد تختلف يوماً عن الرؤية المحلية.",

        // Settings: language, location
        "Language": "اللغة",
        "Clock": "الساعة",
        "System": "النظام",
        "12-hour": "١٢ ساعة",
        "24-hour": "٢٤ ساعة",
        "Use my current location": "استخدام موقعي الحالي",
        "Location access is off. Allow it in System Settings → Privacy & Security → Location Services.":
            "خدمات الموقع متوقفة. اسمح بها من إعدادات النظام ← الخصوصية والأمن ← خدمات الموقع.",
        "Using %@": "الموقع المستخدم: %@",
        "Waiting for location…": "بانتظار تحديد الموقع…",
        "Tell me when I arrive in a new city": "أخبرني عند الوصول إلى مدينة جديدة",
        "City, e.g. Manchester": "المدينة، مثل: الرياض",
        "Find": "بحث",
        "No city chosen yet.": "لم تُختر مدينة بعد.",
        "Couldn't find \"%@\". Check the spelling and your internet connection.":
            "تعذّر العثور على «%@». تحقق من الكتابة ومن اتصال الإنترنت.",

        // Settings: calculation
        "Method": "الطريقة",
        "Asr": "العصر",
        "Standard (Shafi, Maliki, Hanbali)": "الجمهور (الشافعي، المالكي، الحنبلي)",
        "Hanafi": "الحنفي",
        "Adjust to match your mosque, in minutes:": "تعديل بالدقائق ليوافق مسجدك:",
        "Muslim World League": "رابطة العالم الإسلامي",
        "Moonsighting Committee": "لجنة رؤية الهلال",
        "Umm al-Qura (Makkah)": "أم القرى (مكة المكرمة)",
        "Egyptian General Authority": "الهيئة المصرية العامة للمساحة",
        "Karachi (Univ. of Islamic Sciences)": "جامعة العلوم الإسلامية، كراتشي",
        "ISNA (North America)": "الجمعية الإسلامية لأمريكا الشمالية",
        "Dubai": "دبي",
        "Kuwait": "الكويت",
        "Qatar": "قطر",
        "Singapore": "سنغافورة",
        "Tehran": "طهران",
        "Turkey (Diyanet)": "تركيا (رئاسة الشؤون الدينية)",

        // Settings: dropdown, focus, calendar, general
        "Ishraq, midnight, last third and Qibla": "الإشراق ومنتصف الليل والثلث الأخير والقبلة",
        "Prayer log (tick off prayers, streak)": "سجل الصلوات (تسجيل الصلوات والأيام المتتالية)",
        "Tasbih counter": "عدّاد التسبيح",
        "Ramadan countdown": "عدّاد رمضان",
        "In Ramadan": "في رمضان",
        "Always": "دائماً",
        "Off": "متوقف",
        "macOS doesn't let apps switch Focus directly. Create two shortcuts in the Shortcuts app that turn a Focus on and off, then enter their names here.":
            "لا يسمح macOS للتطبيقات بتشغيل وضع التركيز مباشرة. أنشئ اختصارين في تطبيق «الاختصارات» لتشغيل التركيز وإيقافه، ثم اكتب اسميهما هنا.",
        "Shortcut to run at prayer time": "اختصار يُشغَّل عند دخول الوقت",
        "Shortcut to run afterwards": "اختصار يُشغَّل بعد ذلك",
        "Afterwards = %@ min later": "بعد ذلك = بعد %@ د",
        "Add prayer times to Calendar": "إضافة أوقات الصلاة إلى التقويم",
        "Keeps the next 7 days in a separate \"Prayer Times\" calendar. Turning this off leaves that calendar in place; delete it in Calendar to remove the events.":
            "يحفظ أوقات الأيام السبعة القادمة في تقويم مستقل باسم «Prayer Times». إيقاف هذا الخيار يُبقي التقويم كما هو؛ احذفه من تطبيق التقويم لإزالة الأحداث.",
        "Calendar access is off. Allow it in System Settings → Privacy & Security → Calendars.":
            "الوصول إلى التقويم متوقف. اسمح به من إعدادات النظام ← الخصوصية والأمن ← التقويمات.",
        "%@ events in the \"Prayer Times\" calendar, next %@ days.": "%@ حدثاً في تقويم «Prayer Times» للأيام %@ القادمة.",
        "Couldn't update the calendar: %@": "تعذّر تحديث التقويم: %@",
        "Open with ⌃⌥P from anywhere": "الفتح بالاختصار ⌃⌥P من أي مكان",
        "Launch at login": "التشغيل عند تسجيل الدخول",
        "Couldn't change the login item: %@": "تعذّر تغيير عنصر تسجيل الدخول: %@",
        "Clear": "مسح",
        "Choose…": "اختيار…",

        // Notifications
        "Now in %@": "أنت الآن في %@",
        "Prayer times updated for your new location.": "حُدّثت أوقات الصلاة حسب موقعك الجديد.",
        "You missed the %@ alert": "فاتك تنبيه %@",
        "%@ came in at %@, while your Mac was asleep.": "دخل وقت %@ الساعة %@ أثناء سكون الجهاز.",
        "It's time for %@ · %@": "حان وقت %@ · %@",
        "%@ in %@ minutes": "%@ بعد %@ دقيقة",
        "At %@": "الساعة %@",
        "Iqamah for %@": "إقامة %@",
        "Fasting tomorrow": "صيام الغد",
        "PrayerBar test": "تجربة PrayerBar",
        "This is how a prayer-time alert looks.": "هكذا يظهر تنبيه وقت الصلاة.",
    ]
}
