import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:physical_therapy/core/utils/commission_utils.dart';
import 'package:physical_therapy/core/utils/conflict_utils.dart';
import 'package:physical_therapy/core/utils/debt_calculator.dart';
import 'package:physical_therapy/core/utils/home_program_message.dart';
import 'package:physical_therapy/core/utils/legacy_time_parser.dart';
import 'package:physical_therapy/core/utils/maps_route_builder.dart';
import 'package:physical_therapy/core/utils/maps_url_parser.dart';
import 'package:physical_therapy/core/utils/message_signature.dart';
import 'package:physical_therapy/core/utils/phone_utils.dart';
import 'package:physical_therapy/core/utils/plan_calculator.dart';
import 'package:physical_therapy/models/debt_payment_model.dart';
import 'package:physical_therapy/models/home_exercise_model.dart';
import 'package:physical_therapy/models/patient_model.dart';
import 'package:physical_therapy/models/session_model.dart';

void main() {
  group('LegacyTimeParser & combineLegacyDateAndTime', () {
    final baseDate = DateTime(2026, 6, 15);

    test('parses ASCII AM/PM times correctly', () {
      final t1 = combineLegacyDateAndTime(baseDate, '10:30 AM');
      expect(t1, DateTime(2026, 6, 15, 10, 30));

      final t2 = combineLegacyDateAndTime(baseDate, '03:15 PM');
      expect(t2, DateTime(2026, 6, 15, 15, 15));

      final t12am = combineLegacyDateAndTime(baseDate, '12:00 AM');
      expect(t12am, DateTime(2026, 6, 15, 0, 0));

      final t12pm = combineLegacyDateAndTime(baseDate, '12:45 PM');
      expect(t12pm, DateTime(2026, 6, 15, 12, 45));
    });

    test('parses Arabic markers and Arabic-Indic / Persian digits', () {
      final t1 = combineLegacyDateAndTime(baseDate, '١٠:٣٠ ص');
      expect(t1, DateTime(2026, 6, 15, 10, 30));

      final t2 = combineLegacyDateAndTime(baseDate, '٠٤:٢٠ م');
      expect(t2, DateTime(2026, 6, 15, 16, 20));

      // With bidirectional / zero-width characters
      final t3 = combineLegacyDateAndTime(baseDate, '\u200E10:30 \u200Fص');
      expect(t3, DateTime(2026, 6, 15, 10, 30));
    });

    test('parses 24-hour time strings', () {
      final t24 = combineLegacyDateAndTime(baseDate, '18:45');
      expect(t24, DateTime(2026, 6, 15, 18, 45));
    });

    test('returns null for invalid time strings', () {
      expect(combineLegacyDateAndTime(baseDate, ''), isNull);
      expect(combineLegacyDateAndTime(baseDate, 'invalid text'), isNull);
      expect(combineLegacyDateAndTime(baseDate, '25:00'), isNull);
      expect(combineLegacyDateAndTime(baseDate, '10:70'), isNull);
    });
  });

  group('ConflictUtils', () {
    final existing = [
      SessionModel(
        id: 's1',
        patientId: 'p1',
        date: DateTime(2026, 6, 15, 10, 0),
        durationMinutes: 60,
        price: 200,
        paidAmount: 200,
        remainingAmount: 0,
        status: SessionStatus.scheduled,
        notes: '',
      ),
      SessionModel(
        id: 's2',
        patientId: 'p2',
        date: DateTime(2026, 6, 15, 12, 0),
        durationMinutes: 60,
        price: 200,
        paidAmount: 200,
        remainingAmount: 0,
        status: SessionStatus.completed,
        notes: '',
      ),
      SessionModel(
        id: 's3',
        patientId: 'p3',
        date: DateTime(2026, 6, 15, 14, 0),
        durationMinutes: 60,
        price: 200,
        paidAmount: 200,
        remainingAmount: 0,
        status: SessionStatus.cancelled,
        notes: '',
      ),
    ];

    test('detects overlapping scheduled or completed sessions', () {
      // Overlaps with s1 (10:00 - 11:00)
      final conflict1 = ConflictUtils.findConflict(
        start: DateTime(2026, 6, 15, 10, 30),
        durationMinutes: 60,
        status: SessionStatus.scheduled,
        existingSessions: existing,
      );
      expect(conflict1?.id, 's1');

      // Overlaps with s2 (12:00 - 13:00)
      final conflict2 = ConflictUtils.findConflict(
        start: DateTime(2026, 6, 15, 11, 30),
        durationMinutes: 60,
        status: SessionStatus.completed,
        existingSessions: existing,
      );
      expect(conflict2?.id, 's2');
    });

    test('touching boundaries do not conflict', () {
      final noConflict = ConflictUtils.findConflict(
        start: DateTime(2026, 6, 15, 11, 0),
        durationMinutes: 60,
        status: SessionStatus.scheduled,
        existingSessions: existing,
      );
      expect(noConflict, isNull);
    });

    test('cancelled or postponed sessions never block or conflict', () {
      // Proposed session is cancelled -> never conflicts
      final c1 = ConflictUtils.findConflict(
        start: DateTime(2026, 6, 15, 10, 30),
        durationMinutes: 60,
        status: SessionStatus.cancelled,
        existingSessions: existing,
      );
      expect(c1, isNull);

      // Proposed overlaps with cancelled s3 (14:00 - 15:00) -> does not conflict
      final c2 = ConflictUtils.findConflict(
        start: DateTime(2026, 6, 15, 14, 15),
        durationMinutes: 45,
        status: SessionStatus.scheduled,
        existingSessions: existing,
      );
      expect(c2, isNull);
    });

    test('excludeSessionId excludes self when editing', () {
      final conflict = ConflictUtils.findConflict(
        start: DateTime(2026, 6, 15, 10, 0),
        durationMinutes: 60,
        status: SessionStatus.scheduled,
        existingSessions: existing,
        excludeSessionId: 's1',
      );
      expect(conflict, isNull);
    });
  });

  group('DebtCalculator', () {
    final sessions = [
      SessionModel(
        id: 's1',
        patientId: 'p1',
        date: DateTime(2026, 6, 1),
        price: 200,
        paidAmount: 50,
        remainingAmount: 150,
        status: SessionStatus.completed,
        notes: '',
      ),
      SessionModel(
        id: 's2',
        patientId: 'p1',
        date: DateTime(2026, 6, 10),
        price: 200,
        paidAmount: 100,
        remainingAmount: 100,
        status: SessionStatus.completed,
        notes: '',
      ),
      // Cancelled session should not count toward debt
      SessionModel(
        id: 's3',
        patientId: 'p1',
        date: DateTime(2026, 6, 15),
        price: 200,
        paidAmount: 0,
        remainingAmount: 200,
        status: SessionStatus.cancelled,
        notes: '',
      ),
    ];

    test('calculates outstanding debt correctly with repayments', () {
      final payments = [
        DebtPaymentModel(
          id: 'pay1',
          patientId: 'p1',
          amount: 100,
          paidAt: DateTime(2026, 6, 12),
        ),
      ];

      // Total remaining completed = 150 + 100 = 250
      // Total paid = 100
      // Outstanding = 150
      final outstanding = DebtCalculator.calculateOutstandingDebt(
        patientId: 'p1',
        sessions: sessions,
        debtPayments: payments,
      );
      expect(outstanding, 150.0);
    });

    test('outstanding debt never drops below zero', () {
      final overpayments = [
        DebtPaymentModel(
          id: 'pay1',
          patientId: 'p1',
          amount: 500,
          paidAt: DateTime(2026, 6, 12),
        ),
      ];

      final outstanding = DebtCalculator.calculateOutstandingDebt(
        patientId: 'p1',
        sessions: sessions,
        debtPayments: overpayments,
      );
      expect(outstanding, 0.0);
    });

    test('incomeForMonth calculates cash basis correctly', () {
      final payments = [
        DebtPaymentModel(
          id: 'pay1',
          patientId: 'p1',
          amount: 75,
          paidAt: DateTime(2026, 6, 20),
        ),
        DebtPaymentModel(
          id: 'pay2',
          patientId: 'p1',
          amount: 50,
          paidAt: DateTime(2026, 7, 1), // Different month
        ),
      ];

      // Sessions in June: s1 paidAmount=50, s2 paidAmount=100 -> 150
      // Debt payment in June: pay1 amount=75 -> 75
      // Total June income = 225
      final incomeJune = incomeForMonth(
        sessions: sessions,
        debtPayments: payments,
        year: 2026,
        month: 6,
      );
      expect(incomeJune, 225.0);
    });

    test('overpayment on a session offsets older debt (S3)', () {
      // [price 200 paid 100, price 200 paid 300] -> 0
      final sSet1 = [
        SessionModel(
          id: 'a1',
          patientId: 'p1',
          date: DateTime(2026, 6, 1),
          price: 200,
          paidAmount: 100,
          remainingAmount: 100,
          status: SessionStatus.completed,
          notes: '',
        ),
        SessionModel(
          id: 'a2',
          patientId: 'p1',
          date: DateTime(2026, 6, 2),
          price: 200,
          paidAmount: 300,
          remainingAmount: 0, // clamped in Firestore
          status: SessionStatus.completed,
          notes: '',
        ),
      ];
      expect(
        DebtCalculator.calculateOutstandingDebt(
          patientId: 'p1',
          sessions: sSet1,
          debtPayments: [],
        ),
        0.0,
      );

      // [300/100, 200/300] -> 100
      final sSet2 = [
        SessionModel(
          id: 'b1',
          patientId: 'p1',
          date: DateTime(2026, 6, 1),
          price: 300,
          paidAmount: 100,
          remainingAmount: 200,
          status: SessionStatus.completed,
          notes: '',
        ),
        SessionModel(
          id: 'b2',
          patientId: 'p1',
          date: DateTime(2026, 6, 2),
          price: 200,
          paidAmount: 300,
          remainingAmount: 0,
          status: SessionStatus.completed,
          notes: '',
        ),
      ];
      expect(
        DebtCalculator.calculateOutstandingDebt(
          patientId: 'p1',
          sessions: sSet2,
          debtPayments: [],
        ),
        100.0,
      );

      // [200/100] -> 100
      final sSet3 = [
        SessionModel(
          id: 'c1',
          patientId: 'p1',
          date: DateTime(2026, 6, 1),
          price: 200,
          paidAmount: 100,
          remainingAmount: 100,
          status: SessionStatus.completed,
          notes: '',
        ),
      ];
      expect(
        DebtCalculator.calculateOutstandingDebt(
          patientId: 'p1',
          sessions: sSet3,
          debtPayments: [],
        ),
        100.0,
      );

      // [200/100] with debt payment of 100 -> 0
      expect(
        DebtCalculator.calculateOutstandingDebt(
          patientId: 'p1',
          sessions: sSet3,
          debtPayments: [
            DebtPaymentModel(
              id: 'dp1',
              patientId: 'p1',
              amount: 100,
              paidAt: DateTime(2026, 6, 5),
            ),
          ],
        ),
        0.0,
      );
    });
  });

  group('PlanCalculator (Threshold = 1)', () {
    final patientWithPlan = PatientModel(
      id: 'p1',
      name: 'مريض',
      phone: '01000000000',
      address: '',
      medicalNotes: '',
      createdAt: DateTime(2026, 6, 1),
      planTotalSessions: 10,
      planStartDate: DateTime(2026, 6, 1),
    );

    test('calculates used and remaining sessions correctly', () {
      final sessions = [
        // 8 completed sessions in plan window
        for (int i = 0; i < 8; i++)
          SessionModel(
            id: 's$i',
            patientId: 'p1',
            date: DateTime(2026, 6, 2 + i),
            price: 200,
            paidAmount: 200,
            remainingAmount: 0,
            status: SessionStatus.completed,
            notes: '',
          ),
        // One session before plan start (must be ignored)
        SessionModel(
          id: 's_old',
          patientId: 'p1',
          date: DateTime(2026, 5, 20),
          price: 200,
          paidAmount: 200,
          remainingAmount: 0,
          status: SessionStatus.completed,
          notes: '',
        ),
        // One scheduled session (must not count as used)
        SessionModel(
          id: 's_sched',
          patientId: 'p1',
          date: DateTime(2026, 6, 25),
          price: 200,
          paidAmount: 200,
          remainingAmount: 0,
          status: SessionStatus.scheduled,
          notes: '',
        ),
      ];

      final used = PlanCalculator.calculateUsedSessions(
        patient: patientWithPlan,
        sessions: sessions,
      );
      expect(used, 8);

      final remaining = PlanCalculator.calculateRemainingSessions(
        patient: patientWithPlan,
        sessions: sessions,
      );
      expect(remaining, 2);

      // With remaining = 2 and threshold = 1, state should be normal
      expect(
        PlanCalculator.getPlanState(
          patient: patientWithPlan,
          sessions: sessions,
        ),
        PlanState.normal,
      );
    });

    test('triggers PlanState.low only when remaining is exactly 1', () {
      final sessions = [
        for (int i = 0; i < 9; i++)
          SessionModel(
            id: 's$i',
            patientId: 'p1',
            date: DateTime(2026, 6, 2 + i),
            price: 200,
            paidAmount: 200,
            remainingAmount: 0,
            status: SessionStatus.completed,
            notes: '',
          ),
      ];

      final remaining = PlanCalculator.calculateRemainingSessions(
        patient: patientWithPlan,
        sessions: sessions,
      );
      expect(remaining, 1);

      expect(
        PlanCalculator.getPlanState(
          patient: patientWithPlan,
          sessions: sessions,
        ),
        PlanState.low,
      );
    });

    test('triggers PlanState.finished when remaining is 0', () {
      final sessions = [
        for (int i = 0; i < 10; i++)
          SessionModel(
            id: 's$i',
            patientId: 'p1',
            date: DateTime(2026, 6, 2 + i),
            price: 200,
            paidAmount: 200,
            remainingAmount: 0,
            status: SessionStatus.completed,
            notes: '',
          ),
      ];

      final remaining = PlanCalculator.calculateRemainingSessions(
        patient: patientWithPlan,
        sessions: sessions,
      );
      expect(remaining, 0);

      expect(
        PlanCalculator.getPlanState(
          patient: patientWithPlan,
          sessions: sessions,
        ),
        PlanState.finished,
      );
    });
  });

  group('PhoneUtils', () {
    test('normalizes Egyptian numbers correctly', () {
      expect(PhoneUtils.normalizeEgyptPhone('01012345678'), '+201012345678');
      expect(PhoneUtils.normalizeEgyptPhone('+201012345678'), '+201012345678');
      expect(PhoneUtils.normalizeEgyptPhone('00201012345678'), '+201012345678');
      expect(PhoneUtils.normalizeEgyptPhone('010-1234-5678'), '+201012345678');
    });

    test('builds valid WhatsApp URI with encoded message', () {
      final uri = PhoneUtils.buildWhatsAppUri(
        phone: '01012345678',
        message: 'مرحباً بك',
      );
      expect(uri.host, 'wa.me');
      expect(uri.path, '/201012345678');
      expect(uri.queryParameters['text'], 'مرحباً بك');
    });
  });

  group('MapsRouteBuilder', () {
    test('filters and sorts today route stops chronologically', () {
      final p1 = PatientModel(
        id: 'p1',
        name: 'مريض 1',
        phone: '010',
        address: '',
        medicalNotes: '',
        createdAt: DateTime(2026, 6, 1),
        location: const GeoPoint(30.0, 31.0),
      );
      final p2 = PatientModel(
        id: 'p2',
        name: 'مريض 2',
        phone: '011',
        address: '',
        medicalNotes: '',
        createdAt: DateTime(2026, 6, 1),
        location: const GeoPoint(30.1, 31.1),
      );
      final pNoLoc = PatientModel(
        id: 'p3',
        name: 'مريض بدون موقع',
        phone: '012',
        address: '',
        medicalNotes: '',
        createdAt: DateTime(2026, 6, 1),
      );

      final Map<String, PatientModel> map = {'p1': p1, 'p2': p2, 'p3': pNoLoc};

      final sessions = [
        SessionModel(
          id: 's2',
          patientId: 'p2',
          date: DateTime(2026, 6, 15, 14, 0),
          price: 200,
          paidAmount: 200,
          remainingAmount: 0,
          status: SessionStatus.scheduled,
          notes: '',
        ),
        SessionModel(
          id: 's1',
          patientId: 'p1',
          date: DateTime(2026, 6, 15, 10, 0),
          price: 200,
          paidAmount: 200,
          remainingAmount: 0,
          status: SessionStatus.scheduled,
          notes: '',
        ),
        SessionModel(
          id: 's3',
          patientId: 'p3',
          date: DateTime(2026, 6, 15, 12, 0),
          price: 200,
          paidAmount: 200,
          remainingAmount: 0,
          status: SessionStatus.scheduled,
          notes: '',
        ),
      ];

      final stops = MapsRouteBuilder.buildTodayRoute(
        todaySessions: sessions,
        patientsMap: map,
      );

      expect(stops.length, 2);
      expect(stops[0].patient.id, 'p1');
      expect(stops[0].stopNumber, 1);
      expect(stops[1].patient.id, 'p2');
      expect(stops[1].stopNumber, 2);
    });
  });

  group('CommissionUtils (S5)', () {
    test('target 3 reproduces original behavior', () {
      // add completed: 0 -> 1 -> 2 -> 3 -> 3 (capped)
      expect(
        computeNextCommissionCount(
          currentCount: 0,
          target: 3,
          mutationType: CommissionMutationType.add,
          newStatus: SessionStatus.completed,
        ),
        1,
      );
      expect(
        computeNextCommissionCount(
          currentCount: 2,
          target: 3,
          mutationType: CommissionMutationType.add,
          newStatus: SessionStatus.completed,
        ),
        3,
      );
      expect(
        computeNextCommissionCount(
          currentCount: 3,
          target: 3,
          mutationType: CommissionMutationType.add,
          newStatus: SessionStatus.completed,
        ),
        3,
      );

      // update completed <-> other
      expect(
        computeNextCommissionCount(
          currentCount: 2,
          target: 3,
          mutationType: CommissionMutationType.update,
          oldStatus: SessionStatus.completed,
          newStatus: SessionStatus.postponed,
        ),
        1,
      );
      // already due (3): does not decrement
      expect(
        computeNextCommissionCount(
          currentCount: 3,
          target: 3,
          mutationType: CommissionMutationType.update,
          oldStatus: SessionStatus.completed,
          newStatus: SessionStatus.cancelled,
        ),
        3,
      );
      // delete completed
      expect(
        computeNextCommissionCount(
          currentCount: 1,
          target: 3,
          mutationType: CommissionMutationType.delete,
          deletedStatus: SessionStatus.completed,
        ),
        0,
      );
    });

    test('target 1 and target 5 work correctly', () {
      // Target 1: 0 -> 1 (due immediately)
      expect(
        computeNextCommissionCount(
          currentCount: 0,
          target: 1,
          mutationType: CommissionMutationType.add,
          newStatus: SessionStatus.completed,
        ),
        1,
      );
      // Target 1, count 1 (due): does not decrement on update
      expect(
        computeNextCommissionCount(
          currentCount: 1,
          target: 1,
          mutationType: CommissionMutationType.update,
          oldStatus: SessionStatus.completed,
          newStatus: SessionStatus.cancelled,
        ),
        1,
      );

      // Target 5: 3 -> 4 -> 5, and 4 -> 3 on delete
      expect(
        computeNextCommissionCount(
          currentCount: 3,
          target: 5,
          mutationType: CommissionMutationType.add,
          newStatus: SessionStatus.completed,
        ),
        4,
      );
      expect(
        computeNextCommissionCount(
          currentCount: 4,
          target: 5,
          mutationType: CommissionMutationType.delete,
          deletedStatus: SessionStatus.completed,
        ),
        3,
      );
    });
  });

  group('MapsUrlParser (S7b)', () {
    test('parses @lat,lng format', () {
      final loc = parseLatLngFromMapsUrl(
        'https://www.google.com/maps/place/Cairo/@30.0444,31.2357,15z',
      );
      expect(loc?.latitude, closeTo(30.0444, 0.0001));
      expect(loc?.longitude, closeTo(31.2357, 0.0001));
    });

    test('parses q=, ll=, and query= parameters', () {
      final q = parseLatLngFromMapsUrl('https://maps.google.com/?q=30.05,31.24');
      expect(q?.latitude, closeTo(30.05, 0.0001));
      expect(q?.longitude, closeTo(31.24, 0.0001));

      final ll = parseLatLngFromMapsUrl('https://maps.google.com/?ll=29.98,31.12');
      expect(ll?.latitude, closeTo(29.98, 0.0001));
      expect(ll?.longitude, closeTo(31.12, 0.0001));

      final query = parseLatLngFromMapsUrl(
        'https://www.google.com/maps/search/?api=1&query=30.1,31.2',
      );
      expect(query?.latitude, closeTo(30.1, 0.0001));
      expect(query?.longitude, closeTo(31.2, 0.0001));
    });

    test('parses !3dLAT!4dLNG format', () {
      final loc = parseLatLngFromMapsUrl(
        'https://www.google.com/maps/place/foo/data=!3m1!4b1!4m5!3m4!1s0x0:0x0!8m2!3d30.0626!4d31.2497',
      );
      expect(loc?.latitude, closeTo(30.0626, 0.0001));
      expect(loc?.longitude, closeTo(31.2497, 0.0001));
    });

    test('parses plain lat, lng string', () {
      final loc = parseLatLngFromMapsUrl('30.0444, 31.2357');
      expect(loc?.latitude, closeTo(30.0444, 0.0001));
      expect(loc?.longitude, closeTo(31.2357, 0.0001));
    });

    test('returns null for invalid inputs', () {
      expect(parseLatLngFromMapsUrl(''), isNull);
      expect(parseLatLngFromMapsUrl('not a url'), isNull);
      expect(parseLatLngFromMapsUrl('95.0, 31.0'), isNull);
    });
  });

  group('MessageSignature & HomeProgramMessage (H1)', () {
    test('signature with a name', () {
      expect(buildMessageSignature('أحمد'), 'دكتور أحمد');
      expect(buildMessageSignature('  محمد  '), 'دكتور محمد');
    });

    test('signature fallback for null/empty/whitespace name', () {
      expect(buildMessageSignature(null), 'عيادة العلاج الطبيعي');
      expect(buildMessageSignature(''), 'عيادة العلاج الطبيعي');
      expect(buildMessageSignature('   '), 'عيادة العلاج الطبيعي');
    });

    test('one exercise with a link', () {
      final msg = buildHomeProgramMessage(
        patientName: 'علي',
        weekdayText: 'السبت',
        dateText: '2026/12/05',
        exercises: const [
          HomeExerciseModel(
            text: 'تمرين إطالة للظهر 10 مرات',
            videoUrl: 'https://youtu.be/abc123',
          ),
        ],
        doctorName: 'أحمد',
      );
      expect(
        msg,
        'السلام عليكم علي،\n'
        'البرنامج المنزلي المطلوب منك بعد جلسة يوم السبت 2026/12/05:\n'
        '\n'
        'تمرين 1:\n'
        'تمرين إطالة للظهر 10 مرات\n'
        'https://youtu.be/abc123\n'
        '\n'
        'دكتور أحمد',
      );
      expect(msg.endsWith(' '), isFalse);
      expect(msg.endsWith('\n'), isFalse);
    });

    test('two text-only exercises', () {
      final msg = buildHomeProgramMessage(
        patientName: 'سارة',
        weekdayText: 'الأحد',
        dateText: '2026/12/06',
        exercises: const [
          HomeExerciseModel(text: 'تمرين أول'),
          HomeExerciseModel(text: 'تمرين ثاني'),
        ],
        doctorName: '',
      );
      expect(
        msg,
        'السلام عليكم سارة،\n'
        'البرنامج المنزلي المطلوب منك بعد جلسة يوم الأحد 2026/12/06:\n'
        '\n'
        'تمرين 1:\n'
        'تمرين أول\n'
        '\n'
        'تمرين 2:\n'
        'تمرين ثاني\n'
        '\n'
        'عيادة العلاج الطبيعي',
      );
    });

    test('empty exercises skipped and numbering stays sequential', () {
      final msg = buildHomeProgramMessage(
        patientName: 'منى',
        weekdayText: 'الاثنين',
        dateText: '2026/12/07',
        exercises: const [
          HomeExerciseModel(text: '   ', videoUrl: '  '),
          HomeExerciseModel(text: 'تمرين فعلي 1'),
          HomeExerciseModel(text: ''),
          HomeExerciseModel(text: 'تمرين فعلي 2'),
        ],
        doctorName: 'خالد',
      );
      expect(
        msg,
        'السلام عليكم منى،\n'
        'البرنامج المنزلي المطلوب منك بعد جلسة يوم الاثنين 2026/12/07:\n'
        '\n'
        'تمرين 1:\n'
        'تمرين فعلي 1\n'
        '\n'
        'تمرين 2:\n'
        'تمرين فعلي 2\n'
        '\n'
        'دكتور خالد',
      );
    });

    test('link-only exercise is kept', () {
      final msg = buildHomeProgramMessage(
        patientName: 'عمر',
        weekdayText: 'الثلاثاء',
        dateText: '2026/12/08',
        exercises: const [
          HomeExerciseModel(text: '  ', videoUrl: 'https://example.com/v1'),
        ],
        doctorName: 'أحمد',
      );
      expect(
        msg,
        'السلام عليكم عمر،\n'
        'البرنامج المنزلي المطلوب منك بعد جلسة يوم الثلاثاء 2026/12/08:\n'
        '\n'
        'تمرين 1:\n'
        'https://example.com/v1\n'
        '\n'
        'دكتور أحمد',
      );
    });

    test('SessionModel.fromMap tolerates missing or malformed homeProgram', () {
      final missing = SessionModel.fromMap({
        'patientId': 'p1',
        'price': 100,
        'paidAmount': 100,
        'remainingAmount': 0,
        'status': 'completed',
        'notes': '',
      }, 's1');
      expect(missing.homeProgram, isEmpty);

      final malformed = SessionModel.fromMap({
        'patientId': 'p1',
        'price': 100,
        'paidAmount': 100,
        'remainingAmount': 0,
        'status': 'completed',
        'notes': '',
        'homeProgram': [
          'not a map',
          123,
          {'text': 'تمرين صحيح', 'videoUrl': 'https://example.com'},
        ],
      }, 's2');
      expect(malformed.homeProgram.length, 1);
      expect(malformed.homeProgram.first.text, 'تمرين صحيح');
      expect(malformed.homeProgram.first.videoUrl, 'https://example.com');
    });

    test('reminder messages end with doctor signature or fallback (H2)', () {
      expect(
        buildTodayReminderMessage(timeText: '10:00 ص', doctorName: 'أحمد'),
        'مرحباً، تذكير بموعد جلستك اليوم الساعة 10:00 ص\nدكتور أحمد',
      );
      expect(
        buildTodayReminderMessage(timeText: '10:00 ص', doctorName: null),
        'مرحباً، تذكير بموعد جلستك اليوم الساعة 10:00 ص\nعيادة العلاج الطبيعي',
      );
      expect(
        buildSessionReminderMessage(dateText: '2026/12/05', doctorName: 'سارة'),
        'مرحباً، تذكير بموعد جلستك يوم 2026/12/05\nدكتور سارة',
      );
      expect(
        buildPatientReminderMessage(patientName: 'علي', doctorName: ''),
        'مرحباً علي، موعدك القادم في العيادة\nعيادة العلاج الطبيعي',
      );
    });
  });
}
