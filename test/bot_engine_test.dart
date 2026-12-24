import 'package:flutter_test/flutter_test.dart';
import 'package:iyadati/domain/bot_engine.dart';

class FakeData implements BotData {
  final booked = <String>[];
  final cancelled = <String>[];
  final created = <Map<String, String>>[];

  @override
  Future<({String name, String? address, String? phone})> clinic() async =>
      (name: 'العيادة', address: 'الخليل', phone: null);
  @override
  Future<List<(String, String)>> doctors() async => [('d', 'د. أحمد')];
  @override
  Future<List<(String, String)>> patients(String phone) async => [];
  @override
  Future<List<String>> fields(String doctorId) async => ['age'];
  @override
  Future<String> createPatient(String phone, Map<String, String> f) async {
    created.add(f);
    return 'p';
  }

  @override
  Future<List<DateTime>> days(String doctorId) async => [DateTime(2027, 1, 5)];
  @override
  Future<List<int>> slots(String doctorId, DateTime day) async => [600];
  @override
  Future<String?> book(
    String phone,
    String doctorId,
    String patientId,
    DateTime day,
    int start,
    String complaint,
  ) async {
    booked.add('$phone $patientId $start $complaint');
    return null;
  }

  @override
  Future<List<(String, String)>> upcoming(String phone) async => [
    ('a', 'موعد'),
  ];
  @override
  Future<void> cancel(String id) async => cancelled.add(id);
}

void main() {
  test('حجز كامل يطلب رقم المرسل أولاً', () async {
    final data = FakeData();
    final bot = BotEngine(data);
    final s = ChatState();
    expect((await bot.handle(s, 'بدي احجز')).askContact, true);
    s.phone = '970599000111';
    for (final m in [
      'شاركت رقمي',
      'سعيد علي حسن',
      '٣٠',
      'ألم',
      '1',
      '1',
      '1',
    ]) {
      await bot.handle(s, m);
    }
    expect(data.created.single['age'], '30');
    expect(data.booked, ['970599000111 p 600 ألم']);
  });

  test('الإلغاء يحتاج تأكيداً', () async {
    final data = FakeData();
    final bot = BotEngine(data);
    final s = ChatState()..phone = '970599000111';
    await bot.handle(s, 'الغاء الحجز');
    await bot.handle(s, '1');
    expect(data.cancelled, isEmpty);
    await bot.handle(s, '1');
    expect(data.cancelled, ['a']);
  });
}
