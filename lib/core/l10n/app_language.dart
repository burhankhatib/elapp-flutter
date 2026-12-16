import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Supported interface languages matching EL App web preferences.
enum AppLanguage {
  en('en', 'English', 'English', false),
  ar('ar', 'العربية', 'Arabic', true),
  es('es', 'Español', 'Spanish', false),
  fr('fr', 'Français', 'French', false),
  de('de', 'Deutsch', 'German', false),
  tr('tr', 'Türkçe', 'Turkish', false),
  fa('fa', 'فارسی', 'Persian', true),
  ru('ru', 'Русский', 'Russian', false),
  zh('zh', '中文', 'Chinese', false),
  hi('hi', 'हिन्दी', 'Hindi', false);

  const AppLanguage(this.code, this.nativeName, this.englishName, this.isRtl);

  final String code;
  final String nativeName;
  final String englishName;
  final bool isRtl;

  Locale get locale => Locale(code);

  static AppLanguage fromCode(String? raw) {
    if (raw == null || raw.isEmpty) return AppLanguage.en;
    final clean = raw.trim().toLowerCase().split('-').first;
    for (final lang in AppLanguage.values) {
      if (lang.code == clean) return lang;
    }
    return AppLanguage.en;
  }
}

/// Localized UI dictionary maintaining EL App's neutral academic/theological tone (`AGENTS.md`).
class AppStrings {
  const AppStrings(this.language);

  final AppLanguage language;

  bool get isAr => language == AppLanguage.ar;

  String get navChat => isAr ? 'المحادثة' : 'Chat';
  String get navBible => isAr ? 'الكتاب المقدس' : 'Bible';
  String get navStudy => isAr ? 'الدراسة' : 'Study';
  String get navMusic => isAr ? 'ترانيم' : 'Music';
  String get navMenu => isAr ? 'القائمة' : 'Menu';
  String get navExplore => isAr ? 'استكشاف' : 'Explore';
  String get navAccount => isAr ? 'الحساب' : 'Account';

  String get heroSubtitle => isAr
      ? 'مساحة بحث لاهوتي ودراسة كتابية ومقارنة نصية موضوعية'
      : 'Theological AI workspace, scripture reader & comparative study';

  String get askPlaceholder => isAr
      ? 'اسأل في اللاهوت، تفسير الآيات، أو الدراسات المقارنة...'
      : 'Ask about scripture, theology, or comparative texts...';

  String get newChat => isAr ? 'محادثة جديدة' : 'New Chat';
  String get historyTitle => isAr ? 'سجل المحادثات' : 'Conversation History';
  String get noHistory => isAr
      ? 'لا توجد محادثات محفوظة بعد.'
      : 'No saved conversations yet.';
  String get signInForHistory => isAr
      ? 'سجّل الدخول لمزامنة سجل محادثاتك عبر أجهزتك.'
      : 'Sign in to sync your conversation history across devices.';

  List<String> get promptSuggestions => isAr
      ? const [
          'اشرح يوحنا 1: 1 في سياقه التاريخي واللغوي',
          'ما الفرق بين النعمة والأعمال في الرسالة إلى رومية؟',
          'قارن بشكل أكاديمي مفهوم الكلمة في المسيحية والقرآن',
          'لخّص الموعظة على الجبل وتطبيقاتها العملية',
        ]
      : const [
          'Explain John 1:1 in its Greek and historical context',
          'How does Romans explain grace and faith?',
          'Compare the concept of the Word in Christianity and the Quran objectively',
          'Summarize the Sermon on the Mount with key takeaways',
        ];

  String get bibleReaderTab => isAr ? 'القراءة' : 'Read';
  String get scriptureSearchTab => isAr ? 'بحث النصوص' : 'Search';
  String get searchScriptureHint => isAr
      ? 'ابحث في الكتاب المقدس، القرآن، الحديث، أو المكتبة...'
      : 'Search Bible, Quran, Hadith, or theological library...';
  String get askAiAboutVerse => isAr ? 'اسأل الذكاء الاصطناعي عن الآية' : 'Ask AI about this verse';
  String get listenTts => isAr ? 'استماع صوتي' : 'Listen aloud';
  String get shareVerse => isAr ? 'مشاركة الآية' : 'Share verse';
  String get copyText => isAr ? 'نسخ النص' : 'Copy text';
  String get copied => isAr ? 'تم النسخ' : 'Copied to clipboard';
  String get offlineCached => isAr ? 'محفوظ بدون إنترنت' : 'Available offline';

  String get personalBibleStudy => isAr ? 'رحلة دراسة الكتاب المقدس' : 'Personal Bible Study';
  String get comparativeTheology => isAr ? 'اللاهوت المقارن' : 'Comparative Theology';
  String get generateNextLesson => isAr ? 'توليد درس جديد' : 'Generate New Lesson';
  String get simplifyLesson => isAr ? 'تبسيط الشرح' : 'Simplify';
  String get practicalExamples => isAr ? 'أمثلة عملية' : 'Examples';
  String get takeQuiz => isAr ? 'اختبار الفهم' : 'Comprehension Quiz';

  String get libraryTab => isAr ? 'المكتبة' : 'Books';
  String get articlesTab => isAr ? 'المقالات' : 'Articles';
  String get musicTab => isAr ? 'ترانيم' : 'Worship';

  String get guestModeTitle => isAr ? 'وضع الزائر النشط' : 'Guest Session Active';
  String get guestModeSubtitle => isAr
      ? 'سجّل الدخول عبر Clerk لحفظ محادثاتك وملفاتك وتقدمك الدراسي عبر الويب والموبايل.'
      : 'Sign in with Clerk to sync chats, personal files, and study progress across web and mobile.';
  String get signIn => isAr ? 'تسجيل الدخول' : 'Sign In';
  String get signUp => isAr ? 'إنشاء حساب' : 'Create Account';
  String get signOut => isAr ? 'تسجيل الخروج' : 'Sign Out';
  String get continueWithBrowserSso => isAr
      ? 'المتابعة عبر Google'
      : 'Continue with Google';
  String get emailLabel => isAr ? 'البريد الإلكتروني' : 'Email address';
  String get passwordLabel => isAr ? 'كلمة المرور' : 'Password';
  String get verificationCodeLabel => isAr ? 'رمز التحقق' : 'Verification code';
  String get verifyCode => isAr ? 'تأكيد الرمز' : 'Verify Code';

  String get appearanceTitle => isAr ? 'المظهر واللغة' : 'Appearance & Language';
  String get themeSystem => isAr ? 'تلقائي' : 'System';
  String get themeLight => isAr ? 'فاتح' : 'Light';
  String get themeDark => isAr ? 'داكن' : 'Dark';
  String get languageLabel => isAr ? 'لغة الواجهة' : 'Interface Language';
  String get traditionLabel => isAr ? 'التقليد اللاهوتي' : 'Theological Tradition';
  String get preferredBibleLabel => isAr ? 'ترجمة الكتاب المقدس' : 'Preferred Bible Version';

  String get personalFilesTitle => isAr ? 'ملفاتي الشخصية (RAG)' : 'Personal Files (RAG)';
  String get uploadDocument => isAr ? 'رفع مستند' : 'Upload Document';
  String get deleteAccount => isAr ? 'حذف الحساب نهائياً' : 'Delete Account Permanently';
  String get deleteAccountWarning => isAr
      ? 'سيؤدي هذا الإجراء إلى حذف حسابك ومحادثاتك وملفاتك نهائياً. اكتب DELETE للتأكيد.'
      : 'This permanently deletes your account, chats, study progress, and files. Type DELETE to confirm.';

  // Characters & Book Mode
  String get biblicalCharacters => isAr ? 'شخصيات كتابية وتاريخية' : 'Biblical & Historical Characters';
  String get charactersShort => isAr ? 'الشخصيات' : 'Characters';
  String get defaultTheologian => isAr ? 'الباحث اللاهوتي (الافتراضي)' : 'Theologian AI (Default)';
  String get exitCharacterMode => isAr ? 'إنهاء الحوار' : 'Exit';
  String get multiCharacterHint => isAr
      ? 'يمكنك اختيار شخصية واحدة أو أكثر لحوار جماعي مشترك'
      : 'Select one character or combine multiple for a group dialogue';
  String get chatWithBook => isAr ? 'محادثة مع الكتاب' : 'Chat with Book';
  String get readBookPages => isAr ? 'قراءة صفحات الكتاب' : 'Read Book Pages';
  String get activeBookMode => isAr ? 'نمط محادثة الكتاب' : 'Book Chat Mode';
  String get changeBook => isAr ? 'تغيير الكتاب' : 'Change Book';
  String get askBookPlaceholder => isAr
      ? 'اسأل أي سؤال حول محتوى هذا الكتاب...'
      : 'Ask anything grounded in this book...';

  // Related Videos, Personal Instructions, Bookmarks & Study Extras
  String get relatedVideos => isAr ? 'فيديوهات ذات صلة' : 'Related Videos';
  String get generateComparativeStudy =>
      isAr ? 'توليد دراسة مقارنة ذكية' : 'Generate Comparative Study';
  String get personalAiInstructionsTitle =>
      isAr ? 'تخصيص الذكاء الاصطناعي والملف الشخصي' : 'Personal AI Memory & Profile';
  String get personalAiInstructionsHint => isAr
      ? 'اكتب خلفيتك أو أسلوب الشرح المفضل لديك (مثلاً: شرح أكاديمي مبسط مع الآيات الأصلية)...'
      : 'Share your background or preferred explanation style (e.g. concise academic tone with Greek/Hebrew insights)...';
  String get saveProfile => isAr ? 'حفظ التفضيلات' : 'Save Profile';
  String get bookmarksTitle => isAr ? 'الآيات المحفوظة' : 'Saved Bookmarks';
  String get textSizeLabel => isAr ? 'حجم الخط' : 'Reading Text Size';

  // Worship Music Filtering, Ordering, Liked Songs & Playlists
  String get artistsTab => isAr ? 'المرنمون' : 'Artists';
  String get myMusicTab => isAr ? 'مكتبتي' : 'My Music';
  String get likedSongsTitle => isAr ? 'الترانيم المفضلة' : 'Liked Songs';
  String get recentlyPlayedTitle => isAr ? 'استمعت إليها مؤخراً' : 'Recently Played';
  String get playlistsTitle => isAr ? 'قوائم التشغيل' : 'Playlists';
  String get newPlaylist => isAr ? 'قائمة جديدة' : 'New Playlist';
  String get addToPlaylist => isAr ? 'إضافة إلى قائمة تشغيل' : 'Add to Playlist';
  String get sortAndOrder => isAr ? 'الترتيب' : 'Sort';
  String get allArtists => isAr ? 'كل المرنمين' : 'All Artists';
  String get sleepTimer => isAr ? 'مؤقّت النوم' : 'Sleep Timer';

  // Context Explorer (Lexicon & Commentary) + Voice Profiles
  String get contextExplorerTitle =>
      isAr ? 'مستكشف السياق والمعجم' : 'Context & Lexicon Explorer';
  String get commentaryTab => isAr ? 'النص والتفسير' : 'Verse & Commentary';
  String get lexiconTab => isAr ? 'المعجم اليوناني/العبراني' : 'Original Lexicon';
  String get listenChapter => isAr ? 'استماع للفصل' : 'Listen Chapter';
  String get ttsVoiceLabel => isAr ? 'صوت القراءة' : 'Reading Voice';
}

/// Neural Edge-TTS reading voice profiles matching `EDGE_TTS_VOICE_PROFILES` on `elapp.ai`.
enum TtsVoiceProfile {
  cedar('cedar', 'Hamed / Andrew', 'حامد (وقور وطبيعي)'),
  nova('nova', 'Zariyah / Ava', 'زارية (دافئ وواضح)'),
  onyx('onyx', 'Shakir / Brian', 'شاكر (عميق وهادئ)'),
  shimmer('shimmer', 'Salma / Emma', 'سلمى (سردي وناعم)'),
  echo('echo', 'Taim / Ryan', 'تيم (أكاديمي متزن)'),
  sage('sage', 'Amany / Sonia', 'أماني (رصين وواضح)');

  const TtsVoiceProfile(this.id, this.labelEn, this.labelAr);

  final String id;
  final String labelEn;
  final String labelAr;

  String label(bool isAr) => isAr ? labelAr : labelEn;

  static TtsVoiceProfile fromId(String? raw) {
    for (final v in TtsVoiceProfile.values) {
      if (v.id == raw) return v;
    }
    return TtsVoiceProfile.cedar;
  }
}

class TtsVoiceNotifier extends Notifier<TtsVoiceProfile> {
  static const _storageKey = 'elapp_tts_voice_v1';

  @override
  TtsVoiceProfile build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    return TtsVoiceProfile.fromId(prefs.getString(_storageKey));
  }

  Future<void> setVoice(TtsVoiceProfile voice) async {
    state = voice;
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setString(_storageKey, voice.id);
  }
}

final ttsVoiceProvider =
    NotifierProvider<TtsVoiceNotifier, TtsVoiceProfile>(TtsVoiceNotifier.new);

final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('sharedPreferencesProvider must be overridden at startup');
});

class AppLanguageNotifier extends Notifier<AppLanguage> {
  static const _storageKey = 'elapp_interface_language';

  @override
  AppLanguage build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final saved = prefs.getString(_storageKey);
    if (saved != null && saved.trim().isNotEmpty) {
      return AppLanguage.fromCode(saved);
    }
    final deviceCode = ui.PlatformDispatcher.instance.locale.languageCode;
    return AppLanguage.fromCode(deviceCode);
  }

  Future<void> setLanguage(AppLanguage lang) async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setString(_storageKey, lang.code);
    if (state != lang) {
      state = lang;
    }
  }
}

final appLanguageProvider =
    NotifierProvider<AppLanguageNotifier, AppLanguage>(AppLanguageNotifier.new);

final appStringsProvider = Provider<AppStrings>((ref) {
  final lang = ref.watch(appLanguageProvider);
  return AppStrings(lang);
});

class ReadingFontScaleNotifier extends Notifier<double> {
  static const _storageKey = 'elapp_reading_font_scale';

  @override
  double build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    return (prefs.getDouble(_storageKey) ?? 1.0).clamp(0.85, 1.40);
  }

  Future<void> setScale(double next) async {
    final clamped = next.clamp(0.85, 1.40);
    state = clamped;
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setDouble(_storageKey, clamped);
  }
}

final readingFontScaleProvider =
    NotifierProvider<ReadingFontScaleNotifier, double>(
  ReadingFontScaleNotifier.new,
);

class AppThemeModeNotifier extends Notifier<ThemeMode> {
  static const _storageKey = 'elapp_theme_mode';

  @override
  ThemeMode build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final raw = prefs.getString(_storageKey);
    return switch (raw) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (state == mode) return;
    state = mode;
    final prefs = ref.read(sharedPreferencesProvider);
    final value = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    await prefs.setString(_storageKey, value);
  }
}

final appThemeModeProvider =
    NotifierProvider<AppThemeModeNotifier, ThemeMode>(AppThemeModeNotifier.new);
