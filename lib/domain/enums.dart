enum AppointmentStatus {
  upcoming('upcoming', 'قادم'),
  waiting('waiting', 'في الانتظار'),
  inExam('in_exam', 'قيد الكشف'),
  completed('completed', 'مكتمل'),
  cancelled('cancelled', 'ملغي');

  const AppointmentStatus(this.db, this.label);
  final String db;
  final String label;
  static AppointmentStatus fromDb(String v) =>
      values.firstWhere((e) => e.db == v, orElse: () => upcoming);
}

enum AppointmentKind {
  normal('normal', 'عادي'),
  exception('exception', 'استثناء');

  const AppointmentKind(this.db, this.label);
  final String db;
  final String label;
}

enum BookingSource {
  manual('manual', 'يدوي'),
  bot('bot', 'البوت'),
  ai('ai', 'الذكاء الاصطناعي');

  const BookingSource(this.db, this.label);
  final String db;
  final String label;
}

enum FileCategory {
  allergy('allergy', 'حساسية'),
  insurance('insurance', 'بطاقة تأمين'),
  exam('exam', 'كشف قديم'),
  xray('xray', 'أشعة'),
  lab('lab', 'تحاليل');

  const FileCategory(this.db, this.label);
  final String db;
  final String label;
}

/// الحقول التي يمكن للطبيب تفعيلها/إخفاؤها. الاسم والجوال إجباريان دائماً.
const optionalFields = <String, String>{
  'gender': 'الجنس',
  'national_id': 'رقم الهوية',
  'age': 'العمر',
  'allergies': 'الحساسية',
  'chronic_diseases': 'الأمراض المزمنة',
  'current_medications': 'الأدوية الحالية',
  'family_history': 'التاريخ المرضي للعائلة',
  'insurance': 'التأمين الصحي',
  'files': 'صور الكشوفات والأشعة والتحاليل',
};
