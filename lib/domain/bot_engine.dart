/// محادثة الحجز (Dart بحت، قابلة للاختبار). كل ما يخص مريضاً مقيد برقمه الموثّق.
import '../core/format.dart';
import '../core/text_utils.dart';

const maxUpcoming = 3;
const maxPatientsPerPhone = 8;
const emergencyNumber = '101';

class BotReply {
  const BotReply(this.text, {this.askContact = false});
  final String text;
  final bool askContact;
}

abstract class BotData {
  Future<({String name, String? address, String? phone})> clinic();
  Future<List<(String, String)>> doctors();
  Future<List<(String, String)>> patients(String phone);
  Future<List<String>> fields(String doctorId);
  Future<String> createPatient(String phone, Map<String, String> fields);
  Future<List<DateTime>> days(String doctorId);
  Future<List<int>> slots(String doctorId, DateTime day);

  /// يعيد رسالة الخطأ أو null.
  Future<String?> book(
    String phone,
    String doctorId,
    String patientId,
    DateTime day,
    int start,
    String complaint,
  );
  Future<List<(String, String)>> upcoming(String phone);
  Future<void> cancel(String appointmentId);
}

class ChatState {
  String? phone;
  String? lastPatientId;
  String? step;
  String pending = '', doctor = '', patient = '', complaint = '';
  DateTime? day;
  int start = 0;
  List<String> options = [];
  List<String> queue = [];
  Map<String, String> fields = {};
}

const questions = <String, String>{
  'full_name': 'اكتب الاسم الثلاثي للمريض:',
  'gender': 'الجنس؟\n1- ذكر\n2- أنثى',
  'age': 'العمر بالسنوات؟',
  'national_id': 'رقم الهوية؟',
  'allergies': 'هل لديه حساسية؟ من ماذا؟',
  'chronic_diseases': 'هل لديه أمراض مزمنة؟',
  'current_medications': 'ما الأدوية التي يتناولها حالياً؟',
  'family_history': 'هل في العائلة أمراض وراثية أو مزمنة؟',
  'insurance': 'اسم شركة التأمين الصحي؟',
};
const _skipHint = '\n(أرسل - للتخطي)';

/// الجمل الثابتة التي يجوز لـ Gemini تلطيفها.
const stylablePhrases = [
  'اكتب الاسم الثلاثي للمريض:',
  'العمر بالسنوات؟',
  'رقم الهوية؟',
  'هل لديه حساسية؟ من ماذا؟',
  'هل لديه أمراض مزمنة؟',
  'ما الأدوية التي يتناولها حالياً؟',
  'ما سبب الزيارة (الشكوى الأساسية)؟',
  'اختر الطبيب:',
  'الحجز لمن؟',
  'اختر اليوم:',
  'اختر الوقت:',
  'أي موعد تريد إلغاءه؟',
  'متأكد من الإلغاء؟',
  'تم إلغاء الموعد.',
  'لا توجد مواعيد قادمة على رقمك.',
];

class BotEngine {
  BotEngine(this.data);
  final BotData data;

  static const _pickAgain = BotReply('أرسل رقماً من القائمة، أو 0 للرجوع.');

  Future<BotReply> handle(ChatState s, String raw) async {
    var text = raw.trim();
    if (s.step == null || s.step == 'menu') text = _intent(text) ?? text;
    if (toLatinDigits(text) == '0' || s.step == null) {
      s.step = 'menu';
      if (!['1', '2', '3'].contains(toLatinDigits(text))) return _menu();
    }
    final n = toLatinDigits(text);
    switch (s.step) {
      case 'menu':
        if (n == '3') {
          final c = await data.clinic();
          return BotReply(
            '📍 ${c.address ?? 'العنوان غير مسجل بعد'}'
            '${c.phone == null ? '' : '\n📞 ${c.phone}'}\n\nأرسل 0 للقائمة.',
          );
        }
        if (n != '1' && n != '2') return _menu();
        s.pending = n;
        if (s.phone == null) {
          s.step = 'contact';
          return const BotReply(
            'لتأكيد هويتك اضغط زر مشاركة رقم الجوال 👇',
            askContact: true,
          );
        }
        return _start(s);
      case 'contact':
        if (s.phone == null) {
          return const BotReply(
            'استعمل الزر لمشاركة رقمك، أو أرسل 0 للقائمة.',
            askContact: true,
          );
        }
        return _start(s);
      case 'doctor':
        final choice = _pick(s, text);
        if (choice == null) return _pickAgain;
        s.doctor = choice;
        return _askPatient(s);
      case 'patient':
        final choice = _pick(s, text);
        if (choice == null) return _pickAgain;
        if (choice == 'new') return _newPatient(s);
        s.patient = s.lastPatientId = choice;
        return _askComplaint(s);
      case 'field':
        return _field(s, text);
      case 'complaint':
        if (text.isEmpty) return _askComplaint(s);
        s.complaint = text.length > 500 ? text.substring(0, 500) : text;
        return _askDay(s);
      case 'day':
        final choice = _pick(s, text);
        if (choice == null) return _pickAgain;
        final day = parseDay(choice);
        final free = (await data.slots(s.doctor, day)).take(20).toList();
        if (free.isEmpty) return _askDay(s, 'امتلأ هذا اليوم. ');
        s
          ..day = day
          ..step = 'time'
          ..options = [for (final m in free) '$m'];
        return BotReply(
          'اختر الوقت:\n${_numbered([for (final m in free) formatMinutes(m)])}',
        );
      case 'time':
        final choice = _pick(s, text);
        if (choice == null) return _pickAgain;
        s
          ..start = int.parse(choice)
          ..step = 'confirm';
        return BotReply(
          'تأكيد الحجز: ${formatDay(s.day!)} الساعة ${formatMinutes(s.start)}\n'
          '1- تأكيد\n0- إلغاء',
        );
      case 'confirm':
        if (n != '1') return const BotReply('أرسل 1 للتأكيد أو 0 للإلغاء.');
        final error = await data.book(
          s.phone!,
          s.doctor,
          s.patient,
          s.day!,
          s.start,
          s.complaint,
        );
        if (error != null) return _askDay(s, '$error ');
        s.step = null;
        return BotReply(
          '✅ تم الحجز: ${formatDay(s.day!)} الساعة ${formatMinutes(s.start)}\n'
          'إن كانت لديك صور (تقارير، أشعة، تحاليل) أرسلها الآن.\nأرسل 0 للقائمة.',
        );
      case 'cancel':
        final choice = _pick(s, text);
        if (choice == null) return _pickAgain;
        s
          ..options = [choice]
          ..step = 'cancel_confirm';
        return const BotReply('متأكد من الإلغاء؟\n1- نعم\n0- لا');
      case 'cancel_confirm':
        if (n != '1') return const BotReply('أرسل 1 للإلغاء أو 0 للرجوع.');
        s.step = null;
        final mine = await data.upcoming(s.phone!);
        if (!mine.any((a) => a.$1 == s.options.first)) {
          return const BotReply('لم أجد هذا الموعد ضمن مواعيدك القادمة.');
        }
        await data.cancel(s.options.first);
        return const BotReply('تم إلغاء الموعد.');
    }
    s.step = null;
    return _menu();
  }

  Future<BotReply> _menu() async => BotReply(
    'أهلاً بك في ${(await data.clinic()).name} 👋\nهذا رد آلي.\n\n'
    '1- حجز موعد جديد\n2- إلغاء موعد\n3- العنوان والتواصل\n\n'
    'أرسل رقم الخيار، أو 0 للرجوع هنا.\nللحالات الطارئة اتصل $emergencyNumber.',
  );

  // الإلغاء أولاً: «الغاء الحجز» ليست حجزاً.
  String? _intent(String text) {
    final t = text.replaceAll(RegExp('[أإآ]'), 'ا');
    if (t.contains('الغ') || t.contains('كنسل')) return '2';
    if (['عنوان', 'وين', 'موقع'].any(t.contains)) return '3';
    if (t.contains('حجز') || t.contains('موعد')) return '1';
    return null;
  }

  String _numbered(List<String> items) =>
      [for (var i = 0; i < items.length; i++) '${i + 1}- ${items[i]}']
          .join('\n');

  String? _pick(ChatState s, String text) {
    final i = int.tryParse(toLatinDigits(text).trim());
    return i != null && i >= 1 && i <= s.options.length
        ? s.options[i - 1]
        : null;
  }

  Future<BotReply> _start(ChatState s) async {
    if (s.pending == '2') {
      final mine = await data.upcoming(s.phone!);
      if (mine.isEmpty) {
        s.step = null;
        return const BotReply('لا توجد مواعيد قادمة على رقمك.');
      }
      s
        ..step = 'cancel'
        ..options = [for (final a in mine) a.$1];
      return BotReply(
        'أي موعد تريد إلغاءه؟\n${_numbered([for (final a in mine) a.$2])}',
      );
    }
    final doctors = await data.doctors();
    if (doctors.isEmpty) {
      s.step = null;
      return const BotReply('الحجز غير متاح حالياً.');
    }
    if (doctors.length == 1) {
      s.doctor = doctors.first.$1;
      return _askPatient(s);
    }
    s
      ..step = 'doctor'
      ..options = [for (final d in doctors) d.$1];
    return BotReply(
      'اختر الطبيب:\n${_numbered([for (final d in doctors) d.$2])}',
    );
  }

  Future<BotReply> _askPatient(ChatState s) async {
    final known = await data.patients(s.phone!);
    if (known.isEmpty) return _newPatient(s);
    s
      ..step = 'patient'
      ..options = [for (final p in known) p.$1, 'new'];
    return BotReply(
      'الحجز لمن؟\n${_numbered([for (final p in known) p.$2, 'مريض جديد'])}',
    );
  }

  Future<BotReply> _newPatient(ChatState s) async {
    if ((await data.patients(s.phone!)).length >= maxPatientsPerPhone) {
      s.step = null;
      return const BotReply(
        'وصلتم للحد الأقصى من الملفات لهذا الرقم، راجعوا العيادة.',
      );
    }
    s
      ..step = 'field'
      ..queue = ['full_name', ...await data.fields(s.doctor)]
      ..fields = {};
    return BotReply(questions['full_name']!);
  }

  Future<BotReply> _field(ChatState s, String text) async {
    final key = s.queue.first;
    var value = text == '-' && key != 'full_name' ? '' : text;
    if (value.length > 500) value = value.substring(0, 500);
    if (key == 'full_name' && (!isTripleName(value) || value.length > 100)) {
      return const BotReply('نحتاج الاسم الثلاثي كاملاً.');
    }
    if (key == 'gender' && value.isNotEmpty) {
      final g = {'1': 'male', '2': 'female'}[toLatinDigits(value)];
      if (g == null) return const BotReply('أرسل 1 أو 2، أو - للتخطي.');
      value = g;
    }
    if (key == 'age' && value.isNotEmpty) {
      final age = int.tryParse(toLatinDigits(value));
      if (age == null || age < 0 || age > 130) {
        return const BotReply('اكتب العمر كرقم، أو - للتخطي.');
      }
      value = '$age';
    }
    s.fields[key] = value;
    s.queue.removeAt(0);
    if (s.queue.isNotEmpty) {
      return BotReply('${questions[s.queue.first]}$_skipHint');
    }
    s.patient = s.lastPatientId = await data.createPatient(s.phone!, s.fields);
    return _askComplaint(s);
  }

  BotReply _askComplaint(ChatState s) {
    s.step = 'complaint';
    return const BotReply('ما سبب الزيارة (الشكوى الأساسية)؟');
  }

  Future<BotReply> _askDay(ChatState s, [String prefix = '']) async {
    final days = await data.days(s.doctor);
    if (days.isEmpty) {
      s.step = null;
      return BotReply('$prefixلا توجد مواعيد متاحة قريباً، تواصل مع العيادة.');
    }
    s
      ..step = 'day'
      ..options = [for (final d in days) dayKey(d)];
    return BotReply(
      '$prefixاختر اليوم:\n${_numbered([for (final d in days) formatDay(d)])}',
    );
  }
}
