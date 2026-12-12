import 'package:flutter/foundation.dart';

@immutable
class BibleBookMeta {
  const BibleBookMeta({
    required this.key,
    required this.nameEn,
    required this.nameAr,
    required this.chapters,
    required this.isNewTestament,
  });

  final String key;
  final String nameEn;
  final String nameAr;
  final int chapters;
  final bool isNewTestament;

  String displayName(bool isAr) => isAr ? nameAr : nameEn;
}

/// Complete 66-book Old & New Testament metadata matching EL App's `/api/bible` canonical names.
const List<BibleBookMeta> kBibleBooks = [
  BibleBookMeta(key: 'Genesis', nameEn: 'Genesis', nameAr: 'التكوين', chapters: 50, isNewTestament: false),
  BibleBookMeta(key: 'Exodus', nameEn: 'Exodus', nameAr: 'الخروج', chapters: 40, isNewTestament: false),
  BibleBookMeta(key: 'Leviticus', nameEn: 'Leviticus', nameAr: 'اللاويين', chapters: 27, isNewTestament: false),
  BibleBookMeta(key: 'Numbers', nameEn: 'Numbers', nameAr: 'العدد', chapters: 36, isNewTestament: false),
  BibleBookMeta(key: 'Deuteronomy', nameEn: 'Deuteronomy', nameAr: 'التثنية', chapters: 34, isNewTestament: false),
  BibleBookMeta(key: 'Joshua', nameEn: 'Joshua', nameAr: 'يشوع', chapters: 24, isNewTestament: false),
  BibleBookMeta(key: 'Judges', nameEn: 'Judges', nameAr: 'القضاة', chapters: 21, isNewTestament: false),
  BibleBookMeta(key: 'Ruth', nameEn: 'Ruth', nameAr: 'راعوث', chapters: 4, isNewTestament: false),
  BibleBookMeta(key: '1 Samuel', nameEn: '1 Samuel', nameAr: 'صموئيل الأول', chapters: 31, isNewTestament: false),
  BibleBookMeta(key: '2 Samuel', nameEn: '2 Samuel', nameAr: 'صموئيل الثاني', chapters: 24, isNewTestament: false),
  BibleBookMeta(key: '1 Kings', nameEn: '1 Kings', nameAr: 'الملوك الأول', chapters: 22, isNewTestament: false),
  BibleBookMeta(key: '2 Kings', nameEn: '2 Kings', nameAr: 'الملوك الثاني', chapters: 25, isNewTestament: false),
  BibleBookMeta(key: '1 Chronicles', nameEn: '1 Chronicles', nameAr: 'أخبار الأيام الأول', chapters: 29, isNewTestament: false),
  BibleBookMeta(key: '2 Chronicles', nameEn: '2 Chronicles', nameAr: 'أخبار الأيام الثاني', chapters: 36, isNewTestament: false),
  BibleBookMeta(key: 'Ezra', nameEn: 'Ezra', nameAr: 'عزرا', chapters: 10, isNewTestament: false),
  BibleBookMeta(key: 'Nehemiah', nameEn: 'Nehemiah', nameAr: 'نحميا', chapters: 13, isNewTestament: false),
  BibleBookMeta(key: 'Esther', nameEn: 'Esther', nameAr: 'أستير', chapters: 10, isNewTestament: false),
  BibleBookMeta(key: 'Job', nameEn: 'Job', nameAr: 'أيوب', chapters: 42, isNewTestament: false),
  BibleBookMeta(key: 'Psalms', nameEn: 'Psalms', nameAr: 'المزامير', chapters: 150, isNewTestament: false),
  BibleBookMeta(key: 'Proverbs', nameEn: 'Proverbs', nameAr: 'الأمثال', chapters: 31, isNewTestament: false),
  BibleBookMeta(key: 'Ecclesiastes', nameEn: 'Ecclesiastes', nameAr: 'الجامعة', chapters: 12, isNewTestament: false),
  BibleBookMeta(key: 'Song of Solomon', nameEn: 'Song of Solomon', nameAr: 'نشيد الأنشاد', chapters: 8, isNewTestament: false),
  BibleBookMeta(key: 'Isaiah', nameEn: 'Isaiah', nameAr: 'إشعياء', chapters: 66, isNewTestament: false),
  BibleBookMeta(key: 'Jeremiah', nameEn: 'Jeremiah', nameAr: 'إرميا', chapters: 52, isNewTestament: false),
  BibleBookMeta(key: 'Lamentations', nameEn: 'Lamentations', nameAr: 'مراثي إرميا', chapters: 5, isNewTestament: false),
  BibleBookMeta(key: 'Ezekiel', nameEn: 'Ezekiel', nameAr: 'حزقيال', chapters: 48, isNewTestament: false),
  BibleBookMeta(key: 'Daniel', nameEn: 'Daniel', nameAr: 'دانيال', chapters: 12, isNewTestament: false),
  BibleBookMeta(key: 'Hosea', nameEn: 'Hosea', nameAr: 'هوشع', chapters: 14, isNewTestament: false),
  BibleBookMeta(key: 'Joel', nameEn: 'Joel', nameAr: 'يوئيل', chapters: 3, isNewTestament: false),
  BibleBookMeta(key: 'Amos', nameEn: 'Amos', nameAr: 'عاموس', chapters: 9, isNewTestament: false),
  BibleBookMeta(key: 'Obadiah', nameEn: 'Obadiah', nameAr: 'عوبديا', chapters: 1, isNewTestament: false),
  BibleBookMeta(key: 'Jonah', nameEn: 'Jonah', nameAr: 'يونان', chapters: 4, isNewTestament: false),
  BibleBookMeta(key: 'Micah', nameEn: 'Micah', nameAr: 'ميخا', chapters: 7, isNewTestament: false),
  BibleBookMeta(key: 'Nahum', nameEn: 'Nahum', nameAr: 'ناحوم', chapters: 3, isNewTestament: false),
  BibleBookMeta(key: 'Habakkuk', nameEn: 'Habakkuk', nameAr: 'حبقوق', chapters: 3, isNewTestament: false),
  BibleBookMeta(key: 'Zephaniah', nameEn: 'Zephaniah', nameAr: 'صفنيا', chapters: 3, isNewTestament: false),
  BibleBookMeta(key: 'Haggai', nameEn: 'Haggai', nameAr: 'حجي', chapters: 2, isNewTestament: false),
  BibleBookMeta(key: 'Zechariah', nameEn: 'Zechariah', nameAr: 'زكريا', chapters: 14, isNewTestament: false),
  BibleBookMeta(key: 'Malachi', nameEn: 'Malachi', nameAr: 'ملاخي', chapters: 4, isNewTestament: false),
  BibleBookMeta(key: 'Matthew', nameEn: 'Matthew', nameAr: 'متى', chapters: 28, isNewTestament: true),
  BibleBookMeta(key: 'Mark', nameEn: 'Mark', nameAr: 'مرقس', chapters: 16, isNewTestament: true),
  BibleBookMeta(key: 'Luke', nameEn: 'Luke', nameAr: 'لوقا', chapters: 24, isNewTestament: true),
  BibleBookMeta(key: 'John', nameEn: 'John', nameAr: 'يوحنا', chapters: 21, isNewTestament: true),
  BibleBookMeta(key: 'Acts', nameEn: 'Acts', nameAr: 'أعمال الرسل', chapters: 28, isNewTestament: true),
  BibleBookMeta(key: 'Romans', nameEn: 'Romans', nameAr: 'رومية', chapters: 16, isNewTestament: true),
  BibleBookMeta(key: '1 Corinthians', nameEn: '1 Corinthians', nameAr: 'كورنثوس الأولى', chapters: 16, isNewTestament: true),
  BibleBookMeta(key: '2 Corinthians', nameEn: '2 Corinthians', nameAr: 'كورنثوس الثانية', chapters: 13, isNewTestament: true),
  BibleBookMeta(key: 'Galatians', nameEn: 'Galatians', nameAr: 'غلاطية', chapters: 6, isNewTestament: true),
  BibleBookMeta(key: 'Ephesians', nameEn: 'Ephesians', nameAr: 'أفسس', chapters: 6, isNewTestament: true),
  BibleBookMeta(key: 'Philippians', nameEn: 'Philippians', nameAr: 'فيلبي', chapters: 4, isNewTestament: true),
  BibleBookMeta(key: 'Colossians', nameEn: 'Colossians', nameAr: 'كولوسي', chapters: 4, isNewTestament: true),
  BibleBookMeta(key: '1 Thessalonians', nameEn: '1 Thessalonians', nameAr: 'تسالونيكي الأولى', chapters: 5, isNewTestament: true),
  BibleBookMeta(key: '2 Thessalonians', nameEn: '2 Thessalonians', nameAr: 'تسالونيكي الثانية', chapters: 3, isNewTestament: true),
  BibleBookMeta(key: '1 Timothy', nameEn: '1 Timothy', nameAr: 'تيموثاوس الأولى', chapters: 6, isNewTestament: true),
  BibleBookMeta(key: '2 Timothy', nameEn: '2 Timothy', nameAr: 'تيموثاوس الثانية', chapters: 4, isNewTestament: true),
  BibleBookMeta(key: 'Titus', nameEn: 'Titus', nameAr: 'تيطس', chapters: 3, isNewTestament: true),
  BibleBookMeta(key: 'Philemon', nameEn: 'Philemon', nameAr: 'فليمون', chapters: 1, isNewTestament: true),
  BibleBookMeta(key: 'Hebrews', nameEn: 'Hebrews', nameAr: 'العبرانيين', chapters: 13, isNewTestament: true),
  BibleBookMeta(key: 'James', nameEn: 'James', nameAr: 'يعقوب', chapters: 5, isNewTestament: true),
  BibleBookMeta(key: '1 Peter', nameEn: '1 Peter', nameAr: 'بطرس الأولى', chapters: 5, isNewTestament: true),
  BibleBookMeta(key: '2 Peter', nameEn: '2 Peter', nameAr: 'بطرس الثانية', chapters: 3, isNewTestament: true),
  BibleBookMeta(key: '1 John', nameEn: '1 John', nameAr: 'يوحنا الأولى', chapters: 5, isNewTestament: true),
  BibleBookMeta(key: '2 John', nameEn: '2 John', nameAr: 'يوحنا الثانية', chapters: 1, isNewTestament: true),
  BibleBookMeta(key: '3 John', nameEn: '3 John', nameAr: 'يوحنا الثالثة', chapters: 1, isNewTestament: true),
  BibleBookMeta(key: 'Jude', nameEn: 'Jude', nameAr: 'يهوذا', chapters: 1, isNewTestament: true),
  BibleBookMeta(key: 'Revelation', nameEn: 'Revelation', nameAr: 'الرؤيا', chapters: 22, isNewTestament: true),
];

const List<({String code, String label})> kBibleVersions = [
  (code: 'ESV', label: 'ESV (English Standard)'),
  (code: 'SVD', label: 'SVD (فان دايك العربية)'),
  (code: 'KJV', label: 'KJV (King James)'),
  (code: 'NIV', label: 'NIV (New International)'),
  (code: 'NLT', label: 'NLT (New Living)'),
];
