/// نماذج التقارير الطبية حسب الاختصاص (Dart بحت).
/// النماذج الجاهزة عناوين حقول فقط: المحتوى الطبي يكتبه الطبيب.
library;

class Layout {
  const Layout(this.key, this.specialty, this.title, this.fields);
  final String key;
  final String specialty;
  final String title;
  final List<String> fields;
}

/// سطر محفوظ: تعديل نموذج جاهز، أو نموذج جديد (active = false يعني محذوف).
class SavedLayout {
  const SavedLayout(
    this.key,
    this.specialty,
    this.title,
    this.fields,
    this.active,
  );
  final String key;
  final String specialty;
  final String title;
  final String fields; // سطر لكل حقل
  final bool active;
}

List<String> splitFields(String text) => [
  for (final line in text.split('\n'))
    if (line.trim().isNotEmpty) line.trim(),
];

/// النماذج الظاهرة: الجاهزة بعد تطبيق التعديلات والحذف، ثم المضافة.
List<Layout> mergeLayouts(Iterable<SavedLayout> saved) {
  final byKey = {for (final s in saved) s.key: s};
  Layout from(SavedLayout s) =>
      Layout(s.key, s.specialty, s.title, splitFields(s.fields));
  final builtInKeys = {for (final b in builtInLayouts) b.key};
  return [
    for (final b in builtInLayouts)
      if (byKey[b.key] == null)
        b
      else if (byKey[b.key]!.active)
        from(byKey[b.key]!),
    for (final s in byKey.values)
      if (s.active && !builtInKeys.contains(s.key)) from(s),
  ];
}

List<String> specialtiesOf(Iterable<Layout> layouts) => {
  for (final b in builtInLayouts) b.specialty,
  for (final l in layouts) l.specialty,
}.toList();

/// نص التقرير للمشاركة (الحقول الفارغة لا تظهر).
String reportText({
  required String clinic,
  required String doctor,
  required String patient,
  required String day,
  required String title,
  required List<(String, String)> content,
}) => [
  clinic,
  title,
  'المريض: $patient',
  'الطبيب: $doctor',
  'التاريخ: $day',
  for (final (label, value) in content)
    if (value.trim().isNotEmpty) '\n$label:\n${value.trim()}',
].join('\n');

const dentalSpecialty = 'طب الأسنان';
const _dental = dentalSpecialty;
const obgynSpecialty = 'النسائية والتوليد';
const _obgyn = obgynSpecialty;
const heartSpecialty = 'أمراض القلب';
const _heart = heartSpecialty;
const urologySpecialty = 'جراحة المسالك البولية';
const _urology = urologySpecialty;
const internalSpecialty = 'الباطنية';
const _internal = internalSpecialty;
const gastroSpecialty = 'الجهاز الهضمي';
const _gastro = gastroSpecialty;
const endoSpecialty = 'السكري والغدد';
const _endo = endoSpecialty;
const chestSpecialty = 'الأمراض الصدرية';
const _chest = chestSpecialty;
const kidneySpecialty = 'أمراض الكلى';
const _kidney = kidneySpecialty;
const neuroSpecialty = 'جراحة الدماغ والأعصاب';
const _neuro = neuroSpecialty;
const maxilloSpecialty = 'جراحة الوجه والفكين';
const _maxillo = maxilloSpecialty;
const proctoSpecialty = 'جراحة المستقيم والشرج (البواسير)';
const _procto = proctoSpecialty;
const surgerySpecialty = 'الجراحة العامة';
const _surgery = surgerySpecialty;
const sonoSpecialty = 'السونار';
const _sono = sonoSpecialty;
const pedsSpecialty = 'طب الأطفال';
const _peds = pedsSpecialty;
const orthoSpecialty = 'العظام';
const _ortho = orthoSpecialty;
const dermaSpecialty = 'الجلدية';
const _derma = dermaSpecialty;
const eyeSpecialty = 'العيون';
const _eye = eyeSpecialty;
const entSpecialty = 'الأنف والأذن والحنجرة';
const _ent = entSpecialty;
const gpSpecialty = 'الطب العام';
const _gp = gpSpecialty;

const _plan = ['التشخيص', 'العلاج والوصفة', 'تعليمات للمريض', 'موعد المراجعة'];

const builtInLayouts = <Layout>[
  Layout('dental.exam', _dental, 'كشف أسنان', [
    'الشكوى',
    'رقم السن',
    'الفحص السريري',
    'صورة الأشعة',
    ..._plan,
  ]),
  Layout('dental.extraction', _dental, 'تعليمات بعد الخلع', [
    'رقم السن',
    'الإجراء',
    'تعليمات للمريض',
    'الأدوية',
    'موعد المراجعة',
  ]),
  Layout('obgyn.pregnancy', _obgyn, 'متابعة حمل', [
    'آخر دورة',
    'أسبوع الحمل',
    'موعد الولادة المتوقع',
    'الضغط والوزن',
    'نبض الجنين',
    'الفحوصات المطلوبة',
    ..._plan,
  ]),
  Layout('obgyn.exam', _obgyn, 'كشف نسائي', [
    'الشكوى',
    'آخر دورة',
    'التاريخ النسائي',
    'الفحص',
    ..._plan,
  ]),
  Layout('heart.exam', _heart, 'كشف قلب', [
    'الشكوى',
    'ضغط الدم',
    'النبض',
    'تخطيط القلب',
    'إيكو القلب',
    ..._plan,
  ]),
  Layout('urology.exam', _urology, 'كشف مسالك', [
    'الشكوى',
    'أعراض التبول',
    'فحص البول',
    'السونار',
    ..._plan,
  ]),
  Layout('internal.exam', _internal, 'كشف باطني', [
    'الشكوى',
    'العلامات الحيوية',
    'الفحص السريري',
    'الفحوصات المخبرية',
    ..._plan,
  ]),
  Layout('gastro.exam', _gastro, 'كشف جهاز هضمي', [
    'الشكوى',
    'فحص البطن',
    'التنظير',
    'الفحوصات المخبرية',
    ..._plan,
  ]),
  Layout('endo.diabetes', _endo, 'متابعة سكري', [
    'السكر الصائم',
    'السكر التراكمي',
    'الضغط والوزن',
    'فحص القدمين',
    ..._plan,
  ]),
  Layout('chest.exam', _chest, 'كشف صدرية', [
    'الشكوى',
    'التدخين',
    'تشبع الأكسجين',
    'فحص الصدر',
    'الأشعة ووظائف التنفس',
    ..._plan,
  ]),
  Layout('kidney.exam', _kidney, 'متابعة كلى', [
    'الشكوى',
    'ضغط الدم',
    'وظائف الكلى',
    'فحص البول',
    ..._plan,
  ]),
  Layout('neuro.exam', _neuro, 'كشف دماغ وأعصاب', [
    'الشكوى',
    'مستوى الوعي',
    'الفحص العصبي',
    'الرنين أو الطبقي',
    ..._plan,
  ]),
  Layout('maxillo.exam', _maxillo, 'كشف وجه وفكين', [
    'الشكوى',
    'الفحص السريري',
    'الأشعة',
    'الإجراء المقترح',
    ..._plan,
  ]),
  Layout('procto.exam', _procto, 'كشف شرج ومستقيم', [
    'الشكوى',
    'مدة الأعراض',
    'الفحص',
    'المنظار',
    'الإجراء المقترح',
    ..._plan,
  ]),
  Layout('surgery.exam', _surgery, 'تقييم جراحي', [
    'الشكوى',
    'الفحص',
    'الفحوصات',
    'العملية المقترحة',
    ..._plan,
  ]),
  Layout('sono.abdomen', _sono, 'سونار بطن', [
    'الكبد',
    'المرارة والقنوات',
    'البنكرياس',
    'الطحال',
    'الكليتان',
    'المثانة',
    'الخلاصة',
  ]),
  Layout('sono.pregnancy', _sono, 'سونار حمل', [
    'عدد الأجنة',
    'وضعية الجنين',
    'نبض الجنين',
    'القياسات',
    'عمر الحمل',
    'المشيمة',
    'السائل الأمنيوسي',
    'الخلاصة',
  ]),
  Layout('sono.pelvis', _sono, 'سونار حوض', [
    'الرحم',
    'بطانة الرحم',
    'المبيض الأيمن',
    'المبيض الأيسر',
    'المثانة',
    'الخلاصة',
  ]),
  Layout('peds.exam', _peds, 'كشف أطفال', [
    'الشكوى',
    'الوزن والطول',
    'الحرارة',
    'التطعيمات',
    'الفحص',
    ..._plan,
  ]),
  Layout('ortho.exam', _ortho, 'كشف عظام', [
    'الشكوى',
    'مكان الإصابة',
    'الفحص',
    'الأشعة',
    ..._plan,
  ]),
  Layout('derma.exam', _derma, 'كشف جلدية', [
    'الشكوى',
    'المكان والمدة',
    'وصف الآفة',
    ..._plan,
  ]),
  Layout('eye.exam', _eye, 'فحص عيون', [
    'الشكوى',
    'حدة البصر (يمين / يسار)',
    'ضغط العين',
    'قياس النظارة',
    'قاع العين',
    ..._plan,
  ]),
  Layout('ent.exam', _ent, 'كشف أنف وأذن وحنجرة', [
    'الشكوى',
    'الأذن',
    'الأنف',
    'الحلق والحنجرة',
    ..._plan,
  ]),
  Layout('gp.exam', _gp, 'كشف عام', [
    'الشكوى',
    'العلامات الحيوية',
    'الفحص',
    ..._plan,
  ]),
  Layout('gp.sick', _gp, 'تقرير إجازة مرضية', [
    'التشخيص',
    'مدة الإجازة',
    'من تاريخ',
    'ملاحظات',
  ]),
];
