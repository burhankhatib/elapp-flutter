import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../core/l10n/app_language.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/el_media_image.dart';

enum CharacterCategory {
  newTestament('nt', 'New Testament', 'العهد الجديد'),
  oldTestament('ot', 'Old Testament', 'العهد القديم'),
  islamicHistorical('islamic', 'Islamic History', 'التاريخ الإسلامي'),
  special('special', 'Apologetics & Wit', 'شخصيات حوارية');

  const CharacterCategory(this.key, this.labelEn, this.labelAr);

  final String key;
  final String labelEn;
  final String labelAr;

  String label(bool isAr) => isAr ? labelAr : labelEn;
}

@immutable
class BiblicalCharacterMeta {
  const BiblicalCharacterMeta({
    required this.id,
    required this.nameEn,
    required this.nameAr,
    required this.descEn,
    required this.descAr,
    required this.category,
    this.isCalligraphyAvatar = false,
    this.gradientFrom = 0xFF0E7490,
    this.gradientTo = 0xFF1E1B4B,
  });

  final String id;
  final String nameEn;
  final String nameAr;
  final String descEn;
  final String descAr;
  final CharacterCategory category;
  final bool isCalligraphyAvatar;
  final int gradientFrom;
  final int gradientTo;

  String displayName(AppLanguage lang) =>
      lang == AppLanguage.ar ? nameAr : nameEn;

  String displayDescription(AppLanguage lang) =>
      lang == AppLanguage.ar ? descAr : descEn;

  String get portraitUrl => '${AppConfig.apiBaseUrl}/images/characters/$id.png';
}

/// Complete catalog of 47 Biblical, Historical, and Apologetics characters matching `elapp.ai`,
/// maintaining a strictly neutral, non-glorifying academic/theological tone (`AGENTS.md`).
const List<BiblicalCharacterMeta> kBiblicalCharacters = [
  // New Testament (23)
  BiblicalCharacterMeta(
    id: 'jesus',
    nameEn: 'Jesus',
    nameAr: 'يسوع',
    descEn: 'Gospel-grounded dialogue and historical theology',
    descAr: 'حوار قائم على الأناجيل والبحث التاريخي اللاهوتي',
    category: CharacterCategory.newTestament,
  ),
  BiblicalCharacterMeta(
    id: 'paul',
    nameEn: 'Paul',
    nameAr: 'بولس',
    descEn: 'Epistolary-grounded dialogue and apostolic theology',
    descAr: 'حوار قائم على الرسائل اللاهوتية والتعليم الرسولي',
    category: CharacterCategory.newTestament,
  ),
  BiblicalCharacterMeta(
    id: 'peter',
    nameEn: 'Peter',
    nameAr: 'بطرس',
    descEn: 'Apostolic dialogue grounded in the early Church & Epistles',
    descAr: 'حوار رسولي قائم على الكنيسة الأولى ورسائل بطرس',
    category: CharacterCategory.newTestament,
  ),
  BiblicalCharacterMeta(
    id: 'john_apostle',
    nameEn: 'John the Apostle',
    nameAr: 'يوحنا الرسول',
    descEn: 'Theological dialogue focused on love, truth, light, and the Logos',
    descAr: 'حوار لاهوتي يركز على المحبة والحق والنور والكلمة الأزلي',
    category: CharacterCategory.newTestament,
  ),
  BiblicalCharacterMeta(
    id: 'mary',
    nameEn: 'Mary',
    nameAr: 'مريم العذراء',
    descEn: 'Reflective dialogue grounded in the Incarnation & Magnificat',
    descAr: 'حوار تأملي هادئ قائم على سر التجسد ونشيد مريم',
    category: CharacterCategory.newTestament,
  ),
  BiblicalCharacterMeta(
    id: 'john_baptist',
    nameEn: 'John the Baptist',
    nameAr: 'يوحنا المعمدان',
    descEn: 'Prophetic dialogue calling to repentance and preparing the way',
    descAr: 'حوار نبوي يدعو للتوبة والرجوع وتهيئة الطريق',
    category: CharacterCategory.newTestament,
  ),
  BiblicalCharacterMeta(
    id: 'mary_magdalene',
    nameEn: 'Mary Magdalene',
    nameAr: 'مريم المجدلية',
    descEn: 'First-century witness dialogue focused on the Resurrection accounts',
    descAr: 'حوار قائم على شهادتها الأولى لأحداث القيامة في الأناجيل',
    category: CharacterCategory.newTestament,
  ),
  BiblicalCharacterMeta(
    id: 'luke',
    nameEn: 'Luke',
    nameAr: 'لوقا',
    descEn: 'Detailed historical dialogue grounded in Acts and the Gospel',
    descAr: 'حوار تاريخي دقيق مبني على الإنجيل وسفر أعمال الرسل',
    category: CharacterCategory.newTestament,
  ),
  BiblicalCharacterMeta(
    id: 'matthew',
    nameEn: 'Matthew',
    nameAr: 'متى',
    descEn: 'Gospel writer dialogue focusing on kingdom prophecies and fulfilled scripture',
    descAr: 'حوار كاتب الإنجيل الذي يركز على نبوات الملكوت وتتميم الناموس',
    category: CharacterCategory.newTestament,
  ),
  BiblicalCharacterMeta(
    id: 'thomas',
    nameEn: 'Thomas',
    nameAr: 'توما',
    descEn: 'Dialogue on moving from questioning doubt to conviction',
    descAr: 'حوار حول الانتقال من الشك التساؤلي إلى اليقين والإيمان',
    category: CharacterCategory.newTestament,
  ),
  BiblicalCharacterMeta(
    id: 'james_just',
    nameEn: 'James the Just',
    nameAr: 'يعقوب البار',
    descEn: 'Dialogue on practical faith, ethical action, and moral law',
    descAr: 'حوار عملي حول تجسيد الإيمان في الأعمال والعدل والالتزام الأخلاقي',
    category: CharacterCategory.newTestament,
  ),
  BiblicalCharacterMeta(
    id: 'stephen',
    nameEn: 'Stephen',
    nameAr: 'إستفانوس',
    descEn: 'Prophetic dialogue of covenant history and early witness',
    descAr: 'حوار جريء حول تاريخ العهد والشهادة المسيحية المبكرة',
    category: CharacterCategory.newTestament,
  ),
  BiblicalCharacterMeta(
    id: 'martha',
    nameEn: 'Martha',
    nameAr: 'مرثا',
    descEn: 'Hospitable and practical dialogue proclaiming faith in the Resurrection',
    descAr: 'حوار عملي يركز على الخدمة والاعتراف بالقيامة والحياة',
    category: CharacterCategory.newTestament,
  ),
  BiblicalCharacterMeta(
    id: 'mary_bethany',
    nameEn: 'Mary of Bethany',
    nameAr: 'مريم أخت لعازر',
    descEn: 'Quiet dialogue focused on worship, listening, and devotion',
    descAr: 'حوار تأملي هادئ حول الإصغاء للتعليم وسكب الطيب والعبادة',
    category: CharacterCategory.newTestament,
  ),
  BiblicalCharacterMeta(
    id: 'andrew',
    nameEn: 'Andrew',
    nameAr: 'أندراوس',
    descEn: 'Dialogue of early calling and introducing seekers to Jesus',
    descAr: 'حوار حول الدعوة الأولى وتقديم الباحثين إلى يسوع',
    category: CharacterCategory.newTestament,
  ),
  BiblicalCharacterMeta(
    id: 'james_zebedee',
    nameEn: 'James, son of Zebedee',
    nameAr: 'يعقوب بن زبدي',
    descEn: 'Dialogue of apostolic zeal and the inner circle of disciples',
    descAr: 'حوار الحماس الرسولي والشهادة المبكرة ضمن الدائرة المقربة',
    category: CharacterCategory.newTestament,
  ),
  BiblicalCharacterMeta(
    id: 'philip',
    nameEn: 'Philip',
    nameAr: 'فيلبس',
    descEn: 'Dialogue on testing faith, questioning, and guiding seekers',
    descAr: 'حوار تساؤلي عن الإيمان والبحث وإرشاد السائلين',
    category: CharacterCategory.newTestament,
  ),
  BiblicalCharacterMeta(
    id: 'bartholomew',
    nameEn: 'Bartholomew',
    nameAr: 'برثولماوس',
    descEn: 'Dialogue of integrity, early declaration of faith, and mission',
    descAr: 'حوار يركز على النزاهة وإعلان الإيمان والمأمورية الرسولية',
    category: CharacterCategory.newTestament,
  ),
  BiblicalCharacterMeta(
    id: 'james_alphaeus',
    nameEn: 'James, son of Alphaeus',
    nameAr: 'يعقوب بن حلفى',
    descEn: 'Reflective dialogue representing quiet, faithful service',
    descAr: 'حوار رسولي هادئ يركز على الأمانة والخدمة الصامتة',
    category: CharacterCategory.newTestament,
  ),
  BiblicalCharacterMeta(
    id: 'simon_zealot',
    nameEn: 'Simon the Zealot',
    nameAr: 'سمعان القانوي',
    descEn: 'Dialogue of political passion transformed into kingdom devotion',
    descAr: 'حوار حول تحول الحماس السياسي إلى تكريس لملكوت الله',
    category: CharacterCategory.newTestament,
  ),
  BiblicalCharacterMeta(
    id: 'jude_thaddaeus',
    nameEn: 'Jude Thaddaeus',
    nameAr: 'يهوذا تداوس',
    descEn: 'Dialogue of faithful inquiry and holding fast to apostolic teaching',
    descAr: 'حوار تساؤلي حول الثبات في التعليم الرسولي والمحبة',
    category: CharacterCategory.newTestament,
  ),
  BiblicalCharacterMeta(
    id: 'matthias',
    nameEn: 'Matthias',
    nameAr: 'متياس',
    descEn: 'Dialogue of the witness chosen to continue the apostolic mission',
    descAr: 'حوار شاهد عيان للخدمة والقيامة استكمل المأمورية الرسولية',
    category: CharacterCategory.newTestament,
  ),
  BiblicalCharacterMeta(
    id: 'judas_iscariot',
    nameEn: 'Judas Iscariot',
    nameAr: 'يهوذا الإسخريوطي',
    descEn: 'Cautionary dialogue on greed, betrayal, and moral tragedy',
    descAr: 'حوار تحذيري حول الطمع ومأساة الخيانة وتكلفة عدم الأمانة',
    category: CharacterCategory.newTestament,
  ),

  // Old Testament (19)
  BiblicalCharacterMeta(
    id: 'moses',
    nameEn: 'Moses',
    nameAr: 'موسى',
    descEn: 'Torah-grounded dialogue and covenant theology',
    descAr: 'حوار قائم على التوراة وعقيدة العهد',
    category: CharacterCategory.oldTestament,
  ),
  BiblicalCharacterMeta(
    id: 'abraham',
    nameEn: 'Abraham',
    nameAr: 'إبراهيم',
    descEn: 'Genesis-grounded covenant dialogue and patriarchal theology',
    descAr: 'حوار قائم على سفر التكوين وعقيدة عهد الإيمان والآباء',
    category: CharacterCategory.oldTestament,
  ),
  BiblicalCharacterMeta(
    id: 'david',
    nameEn: 'David',
    nameAr: 'داود',
    descEn: 'Psalms-grounded dialogue and royal messianic theology',
    descAr: 'حوار قائم على المزامير واللاهوت الملوكي والرجاء المسياوي',
    category: CharacterCategory.oldTestament,
  ),
  BiblicalCharacterMeta(
    id: 'solomon',
    nameEn: 'Solomon',
    nameAr: 'سليمان',
    descEn: 'Dialogue of wisdom, proverbs, and philosophical reflection',
    descAr: 'حوار حكيم مستمد من أسفار الأمثال والجامعة ونشيد الأنشاد',
    category: CharacterCategory.oldTestament,
  ),
  BiblicalCharacterMeta(
    id: 'isaiah',
    nameEn: 'Isaiah',
    nameAr: 'إشعياء',
    descEn: 'Prophetic dialogue grounded in messianic prophecies',
    descAr: 'حوار نبوي قائم على سفر إشعياء والنبوءات المسياوية',
    category: CharacterCategory.oldTestament,
  ),
  BiblicalCharacterMeta(
    id: 'elijah',
    nameEn: 'Elijah',
    nameAr: 'إيليا',
    descEn: 'Prophetic dialogue defending monotheistic covenant worship',
    descAr: 'حوار نبوي دفاعي يركز على الأمانة للعهد في مواجهة الوثنية',
    category: CharacterCategory.oldTestament,
  ),
  BiblicalCharacterMeta(
    id: 'daniel',
    nameEn: 'Daniel',
    nameAr: 'دانيال',
    descEn: 'Apocalyptic prophetic dialogue and faithfulness in exile',
    descAr: 'حوار نبوي ورؤى كتابية وثبات الإيمان في أرض السبي',
    category: CharacterCategory.oldTestament,
  ),
  BiblicalCharacterMeta(
    id: 'joseph',
    nameEn: 'Joseph',
    nameAr: 'يوسف',
    descEn: 'Dialogue of faithfulness under trial and providence',
    descAr: 'حوار هادئ يركز على النزاهة والأمانة والتدبير في المحن',
    category: CharacterCategory.oldTestament,
  ),
  BiblicalCharacterMeta(
    id: 'noah',
    nameEn: 'Noah',
    nameAr: 'نوح',
    descEn: 'Dialogue of righteousness, covenant promise, and the Ark',
    descAr: 'حوار يركز على البر والطاعة وعهد القوس في سفر التكوين',
    category: CharacterCategory.oldTestament,
  ),
  BiblicalCharacterMeta(
    id: 'joshua',
    nameEn: 'Joshua',
    nameAr: 'يشوع',
    descEn: 'Courageous dialogue on leadership and covenant faithfulness',
    descAr: 'حوار يركز على القيادة الشجاعة والأمانة للعهد',
    category: CharacterCategory.oldTestament,
  ),
  BiblicalCharacterMeta(
    id: 'deborah',
    nameEn: 'Deborah',
    nameAr: 'دبورة',
    descEn: 'Dialogue of courage, wise judgment, and prophetic song',
    descAr: 'حوار حول القضاء والقيادة الشجاعة ونشيد دبورة في سفر القضاة',
    category: CharacterCategory.oldTestament,
  ),
  BiblicalCharacterMeta(
    id: 'samuel',
    nameEn: 'Samuel',
    nameAr: 'صموئيل',
    descEn: 'Dialogue spanning the transition from Judges to Monarchy',
    descAr: 'حوار يمثل الانتقال التاريخي من عصر القضاة إلى عهد الملوك',
    category: CharacterCategory.oldTestament,
  ),
  BiblicalCharacterMeta(
    id: 'jeremiah',
    nameEn: 'Jeremiah',
    nameAr: 'إرميا',
    descEn: 'Prophetic dialogue of the New Covenant and lament',
    descAr: 'حوار نبوي حول وعد العهد الجديد والرثاء والرجاء وسط الضيق',
    category: CharacterCategory.oldTestament,
  ),
  BiblicalCharacterMeta(
    id: 'job',
    nameEn: 'Job',
    nameAr: 'أيوب',
    descEn: 'Dialogue on innocent suffering, perseverance, and sovereignty',
    descAr: 'حوار فلسفي ولاهوتي حول المعاناة والصبر والسيادة الإلهية',
    category: CharacterCategory.oldTestament,
  ),
  BiblicalCharacterMeta(
    id: 'sarah',
    nameEn: 'Sarah',
    nameAr: 'سارة',
    descEn: 'Reflective dialogue on faith, patience, and covenant promise',
    descAr: 'حوار تأملي حول الإيمان والانتظار وعقيدة الوعد',
    category: CharacterCategory.oldTestament,
  ),
  BiblicalCharacterMeta(
    id: 'jonah',
    nameEn: 'Jonah',
    nameAr: 'يونان',
    descEn: 'Dialogue on repentance, mercy, and universal compassion',
    descAr: 'حوار حول التوبة والغفران والرحمة الشاملة للأمم',
    category: CharacterCategory.oldTestament,
  ),
  BiblicalCharacterMeta(
    id: 'nehemiah',
    nameEn: 'Nehemiah',
    nameAr: 'نحميا',
    descEn: 'Dialogue on focused leadership, rebuilding, and restoration',
    descAr: 'حوار عملي حول القيادة والتنظيم وإعادة بناء الأسوار',
    category: CharacterCategory.oldTestament,
  ),
  BiblicalCharacterMeta(
    id: 'ruth',
    nameEn: 'Ruth',
    nameAr: 'راعوث',
    descEn: 'Dialogue of covenant loyalty, kindness, and kinsman redemption',
    descAr: 'حوار تأملي حول الوفاء والعهد ومفهوم الولي الفادي',
    category: CharacterCategory.oldTestament,
  ),
  BiblicalCharacterMeta(
    id: 'esther',
    nameEn: 'Esther',
    nameAr: 'أستير',
    descEn: 'Dialogue of courage, providence, and historical deliverance',
    descAr: 'حوار شجاع حول العناية التاريخية وإنقاذ شعبها في فارس',
    category: CharacterCategory.oldTestament,
  ),

  // Islamic Historical (10 — neutral historical framing per AGENTS.md)
  BiblicalCharacterMeta(
    id: 'muhammad',
    nameEn: 'Muhammad',
    nameAr: 'محمد',
    descEn: 'Historical dialogue grounded in the Quran and early Hadith corpus',
    descAr: 'حوار تاريخي قائم على نصوص القرآن والحديث والسيرة المبكرة',
    category: CharacterCategory.islamicHistorical,
    isCalligraphyAvatar: true,
    gradientFrom: 0xFF064E3B,
    gradientTo: 0xFF022C22,
  ),
  BiblicalCharacterMeta(
    id: 'khadija',
    nameEn: 'Khadija',
    nameAr: 'خديجة',
    descEn: 'Historical dialogue of the early Meccan period in Islamic tradition',
    descAr: 'حوار تاريخي يتناول الحقبة المكية المبكرة في المصادر الإسلامية',
    category: CharacterCategory.islamicHistorical,
    isCalligraphyAvatar: true,
    gradientFrom: 0xFF831843,
    gradientTo: 0xFF500724,
  ),
  BiblicalCharacterMeta(
    id: 'abu_bakr',
    nameEn: 'Abu Bakr',
    nameAr: 'أبو بكر',
    descEn: 'Historical dialogue grounded in early Islamic biography and succession',
    descAr: 'حوار تاريخي قائم على مصادر السيرة والخلافة المبكرة',
    category: CharacterCategory.islamicHistorical,
    isCalligraphyAvatar: true,
    gradientFrom: 0xFF1E3A8A,
    gradientTo: 0xFF172554,
  ),
  BiblicalCharacterMeta(
    id: 'umar',
    nameEn: 'Umar',
    nameAr: 'عمر',
    descEn: 'Historical dialogue focused on early governance, jurisprudence, and conquests',
    descAr: 'حوار تاريخي يتناول الإدارة والقضاء والفتوحات في التراث الإسلامي',
    category: CharacterCategory.islamicHistorical,
    isCalligraphyAvatar: true,
    gradientFrom: 0xFF78350F,
    gradientTo: 0xFF451A03,
  ),
  BiblicalCharacterMeta(
    id: 'uthman',
    nameEn: 'Uthman',
    nameAr: 'عثمان',
    descEn: 'Caliphate history dialogue focused on codex standardization and administration',
    descAr: 'حوار تاريخي حول جمع المصحف وإدارة الدولة في الحقبة المبكرة',
    category: CharacterCategory.islamicHistorical,
    isCalligraphyAvatar: true,
    gradientFrom: 0xFF4C1D95,
    gradientTo: 0xFF2E1065,
  ),
  BiblicalCharacterMeta(
    id: 'ali',
    nameEn: 'Ali',
    nameAr: 'علي',
    descEn: 'Historical dialogue grounded in early sermons, letters, and Islamic history',
    descAr: 'حوار تاريخي قائم على الخطب والرسائل المنسوبة إليه في المصادر التراثية',
    category: CharacterCategory.islamicHistorical,
    isCalligraphyAvatar: true,
    gradientFrom: 0xFF0F172A,
    gradientTo: 0xFF020617,
  ),
  BiblicalCharacterMeta(
    id: 'aisha',
    nameEn: 'Aisha',
    nameAr: 'عائشة',
    descEn: 'Historical dialogue grounded in early jurisprudence and Hadith transmission',
    descAr: 'حوار تاريخي يركز على رواية الحديث والفقه في المصادر الإسلامية',
    category: CharacterCategory.islamicHistorical,
    isCalligraphyAvatar: true,
    gradientFrom: 0xFFC2410C,
    gradientTo: 0xFF7C2D12,
  ),
  BiblicalCharacterMeta(
    id: 'ibn_masud',
    nameEn: "Ibn Mas'ud",
    nameAr: 'ابن مسعود',
    descEn: 'Scholarly historical dialogue on early Quranic readings and transmission',
    descAr: 'حوار تاريخي حول قراءات المصحف ونقل النصوص في القرن الأول',
    category: CharacterCategory.islamicHistorical,
    isCalligraphyAvatar: true,
    gradientFrom: 0xFF14532D,
    gradientTo: 0xFF052E16,
  ),
  BiblicalCharacterMeta(
    id: 'ibn_abbas',
    nameEn: 'Ibn Abbas',
    nameAr: 'ابن عباس',
    descEn: 'Explanatory dialogue focused on early Tafsir traditions and exegesis',
    descAr: 'حوار تفسيري حول أسباب النزول وتأويل النصوص في كتب التفسير المبكرة',
    category: CharacterCategory.islamicHistorical,
    isCalligraphyAvatar: true,
    gradientFrom: 0xFF713F12,
    gradientTo: 0xFF422006,
  ),
  BiblicalCharacterMeta(
    id: 'fatima',
    nameEn: 'Fatima',
    nameAr: 'فاطمة',
    descEn: 'Historical dialogue on early succession and inheritance accounts',
    descAr: 'حوار تاريخي يتناول سيرة فاطمة وروايات الإرث والخلافة المبكرة',
    category: CharacterCategory.islamicHistorical,
    isCalligraphyAvatar: true,
    gradientFrom: 0xFF581C87,
    gradientTo: 0xFF3B0764,
  ),

  // Special Apologetics Personas (5)
  BiblicalCharacterMeta(
    id: 'abu_el_ezz',
    nameEn: 'Abu Ali',
    nameAr: 'أبو علي',
    descEn: 'Sharp comparative apologetics dialogue with Middle Eastern wit',
    descAr: 'حوار دفاعي مقارن ساخر يفند الادعاءات بأسلوب مباشر',
    category: CharacterCategory.special,
  ),
  BiblicalCharacterMeta(
    id: 'mahmoud_william',
    nameEn: 'Mahmoud William',
    nameAr: 'محمود وليم',
    descEn: 'Upper Egyptian comparative apologetics dialogue with Sa\'idi wit',
    descAr: 'حوار دفاعي مقارن خفيف الظل باللهجة الصعيدية المصرية',
    category: CharacterCategory.special,
  ),
  BiblicalCharacterMeta(
    id: 'pastor_chip',
    nameEn: 'Pastor Chip',
    nameAr: 'الراعي تشيب',
    descEn: 'Straight-talking Midwest pastor focused on plain biblical theology',
    descAr: 'راعٍ صريح من الغرب الأوسط الأمريكي يشرح اللاهوت بوضوح مباشر',
    category: CharacterCategory.special,
  ),
  BiblicalCharacterMeta(
    id: 'brother_jax',
    nameEn: 'Brother Jax',
    nameAr: 'الأخ جاكس',
    descEn: 'Calm Texas apologetics voice with sharp clarity on the Gospel',
    descAr: 'محاور هادئ من تكساس يجمع بين الطرافة والوضوح الكتابي',
    category: CharacterCategory.special,
  ),
  BiblicalCharacterMeta(
    id: 'doc_reed',
    nameEn: 'Doc Reed',
    nameAr: 'الدكتور ريد',
    descEn: 'Concise East Coast apologetics analyst — verse first, zero padding',
    descAr: 'محلل دفاعي مقتضب يقدم الشاهد النصي والحجة مباشرة بدون إطالة',
    category: CharacterCategory.special,
  ),
];

const List<String> kShowcaseCharacterIds = [
  'jesus',
  'moses',
  'paul',
  'mary',
];

BiblicalCharacterMeta? findBiblicalCharacter(String? rawIdOrName) {
  if (rawIdOrName == null || rawIdOrName.trim().isEmpty) return null;
  final normalized = rawIdOrName.trim().toLowerCase();
  final resolvedId = normalized == 'abu_ali' ? 'abu_el_ezz' : normalized;
  for (final c in kBiblicalCharacters) {
    if (c.id == resolvedId ||
        c.nameEn.toLowerCase() == normalized ||
        c.nameAr == rawIdOrName.trim()) {
      return c;
    }
  }
  return null;
}

List<String> parsePersonaIds(String? rawPersona) {
  if (rawPersona == null || rawPersona.trim().isEmpty) return const [];
  final parts = rawPersona
      .split(',')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty && s != 'theologian')
      .toList();
  final valid = <String>[];
  for (final p in parts) {
    final c = findBiblicalCharacter(p);
    if (c != null && !valid.contains(c.id)) {
      valid.add(c.id);
    }
  }
  return valid;
}

@immutable
class CharacterDialogueBlock {
  const CharacterDialogueBlock({
    required this.character,
    required this.content,
  });

  final BiblicalCharacterMeta? character;
  final String content;
}

final RegExp _wrappedSpeakerTagRe = RegExp(
  r'(<p>|<div>|<br\s*/?>)?\s*(<strong>|<b>|<em>|<i>)?\s*\[([^\]]+)\]:\s*(</strong>|</b>|</em>|</i>)?\s*',
  caseSensitive: false,
);

final RegExp _plainSpeakerTagRe = RegExp(r'\[([^\]]+)\]:\s*');

/// Splits multi-character or tagged responses (`[paul]: ... [peter]: ...`) into speaker turns
/// matching `parseDialogue` in `ahgpt2/components/left-chat-panel.tsx`.
List<CharacterDialogueBlock> parseCharacterDialogueBlocks(String rawText) {
  if (!rawText.contains('[')) {
    return [CharacterDialogueBlock(character: null, content: rawText)];
  }

  final preprocessed = rawText.replaceAllMapped(_wrappedSpeakerTagRe, (m) {
    final leadingTag = m.group(1) ?? '';
    final charName = m.group(3) ?? '';
    final found = findBiblicalCharacter(charName);
    if (found != null) {
      return '[${found.id}]: $leadingTag';
    }
    return m.group(0) ?? '';
  });

  final blocks = <CharacterDialogueBlock>[];
  var lastIndex = 0;
  BiblicalCharacterMeta? currentChar;

  for (final match in _plainSpeakerTagRe.allMatches(preprocessed)) {
    final candidate = findBiblicalCharacter(match.group(1));
    if (candidate == null) continue;

    final prevText = preprocessed.substring(lastIndex, match.start);
    if (prevText.trim().isNotEmpty || currentChar != null) {
      if (prevText.trim().isNotEmpty) {
        blocks.add(
          CharacterDialogueBlock(
            character: currentChar,
            content: prevText.trim(),
          ),
        );
      }
    }
    currentChar = candidate;
    lastIndex = match.end;
  }

  final remaining = preprocessed.substring(lastIndex);
  if (remaining.trim().isNotEmpty || currentChar != null) {
    blocks.add(
      CharacterDialogueBlock(
        character: currentChar,
        content: remaining.trim(),
      ),
    );
  }

  return blocks.isEmpty
      ? [CharacterDialogueBlock(character: null, content: rawText)]
      : blocks;
}

class BiblicalCharacterAvatar extends StatelessWidget {
  const BiblicalCharacterAvatar({
    super.key,
    required this.character,
    this.size = 34,
    this.showBorder = true,
    this.highlightBorder = false,
  });

  final BiblicalCharacterMeta character;
  final double size;
  final bool showBorder;
  final bool highlightBorder;

  @override
  Widget build(BuildContext context) {
    final colors = context.elColors;
    final borderColor = highlightBorder
        ? colors.primaryCyan
        : (showBorder ? colors.border : Colors.transparent);

    if (character.isCalligraphyAvatar) {
      final label = character.nameAr;
      return Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(character.gradientFrom),
              Color(character.gradientTo),
            ],
          ),
          border: Border.all(
            color: borderColor,
            width: highlightBorder ? 1.8 : 1.0,
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: label.length > 5 ? size * 0.28 : size * 0.36,
              height: 1.1,
            ),
          ),
        ),
      );
    }

    final fallback = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: [
            Color(character.gradientFrom),
            Color(character.gradientTo),
          ],
        ),
      ),
      child: Text(
        character.nameEn.characters.first.toUpperCase(),
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w800,
          fontSize: size * 0.42,
        ),
      ),
    );

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: borderColor,
          width: highlightBorder ? 1.8 : 1.0,
        ),
      ),
      child: ClipOval(
        child: ElMediaImage(
          imageUrl: character.portraitUrl,
          width: size,
          height: size,
          fit: BoxFit.cover,
          fallback: fallback,
        ),
      ),
    );
  }
}
