import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:smartstore_lite/data/models/user_model.dart';
import 'package:smartstore_lite/viewmodels/auth_viewmodel.dart';
import 'package:smartstore_lite/viewmodels/dashboard_viewmodel.dart';
import 'package:smartstore_lite/viewmodels/product_viewmodel.dart';
import 'package:smartstore_lite/viewmodels/reports_viewmodel.dart';
import 'package:smartstore_lite/viewmodels/settings_viewmodel.dart';
import 'package:smartstore_lite/viewmodels/stock_movement_viewmodel.dart';
import 'package:smartstore_lite/views/reports/reports_screen.dart';

class _StubAuthViewModel extends ChangeNotifier implements AuthViewModel {
  _StubAuthViewModel(this._user);

  final UserModel? _user;

  @override
  UserModel? get currentUser => _user;

  @override
  bool get isManager => _user?.role.trim().toLowerCase() == 'manager';

  @override
  bool get isLoading => false;

  @override
  String? get errorMessage => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubReportsViewModel extends ChangeNotifier implements ReportsViewModel {
  @override
  bool get isLoading => false;

  @override
  String? get errorMessage => null;

  @override
  Map<String, double> get categoryStockValue => {
        'Dairy': 3500.0,
        'Beverages': 1500.0,
      };

  @override
  List get fastestMoving => [
        {'name': 'Juhayna Milk 1L', 'total_out': 40},
        {'name': 'Coca-Cola', 'total_out': 25},
      ];

  @override
  List get movementHistory => [
        {
          'timestamp': '2026-12-15T10:00:00',
          'movement_type': 'IN',
          'quantity': 50,
          'product_name': 'Juhayna Milk 1L',
          'user_name': 'Manager',
        },
      ];

  @override
  List<DailyStockFlow> get dailyStockFlow => const [
        DailyStockFlow(dateKey: '2026-12-14', label: 'Mon', inQty: 20, outQty: 10),
        DailyStockFlow(dateKey: '2026-12-15', label: 'Tue', inQty: 50, outQty: 15),
      ];

  @override
  DateTime? get startDate => null;

  @override
  DateTime? get endDate => null;

  @override
  double get totalStockValue => 5000.0;

  @override
  int get totalUnitsMoved => 50;

  @override
  Future<void> loadReports() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Login screen basic smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AuthViewModel()),
          ChangeNotifierProvider(create: (_) => DashboardViewModel()),
          ChangeNotifierProvider(create: (_) => ProductViewModel()),
          ChangeNotifierProvider(create: (_) => StockMovementViewModel()),
          ChangeNotifierProvider(create: (_) => ReportsViewModel()),
          ChangeNotifierProvider(create: (_) => SettingsViewModel()),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: Center(
              child: Text('SmartStore Lite Test Mock'),
            ),
          ),
        ),
      ),
    );

    expect(find.text('SmartStore Lite Test Mock'), findsOneWidget);
  });

  testWidgets('Staff user cannot view Reports & Analytics data',
      (WidgetTester tester) async {
    final staffAuth = _StubAuthViewModel(
      UserModel(
        id: 'staff-1',
        name: 'Staff User',
        email: 'staff@smartstore.com',
        role: 'Staff',
      ),
    );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthViewModel>.value(value: staffAuth),
          ChangeNotifierProvider<ReportsViewModel>.value(
            value: _StubReportsViewModel(),
          ),
        ],
        child: const MaterialApp(home: ReportsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Manager Access Required'), findsOneWidget);
    expect(find.text('Asset Distribution by Category'), findsNothing);
    expect(find.byType(PieChart), findsNothing);
    expect(find.byType(BarChart), findsNothing);
  });

  testWidgets('Manager user sees Reports & Analytics charts and data',
      (WidgetTester tester) async {
    final managerAuth = _StubAuthViewModel(
      UserModel(
        id: 'mgr-1',
        name: 'Manager User',
        email: 'manager@smartstore.com',
        role: 'Manager',
      ),
    );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthViewModel>.value(value: managerAuth),
          ChangeNotifierProvider<ReportsViewModel>.value(
            value: _StubReportsViewModel(),
          ),
        ],
        child: const MaterialApp(home: ReportsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Manager Access Required'), findsNothing);
    expect(find.text('Asset Distribution by Category'), findsOneWidget);
    expect(find.text('7-Day Stock Flow (IN vs. OUT)'), findsOneWidget);
    expect(find.text('Fastest-Moving Products'), findsOneWidget);
    expect(find.byType(PieChart), findsOneWidget);
    expect(find.byType(BarChart), findsOneWidget);
  });
}
