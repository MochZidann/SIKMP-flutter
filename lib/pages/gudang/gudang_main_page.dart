import 'package:flutter/material.dart';
import '../../core/widgets/app_top_bar_title.dart';
import '../../core/widgets/smooth_animations.dart';
import '../../services/auth_service.dart';
import '../ai/ai_assistant_page.dart';
import '../common/koperasi_map_page.dart';
import '../login_page.dart';
import 'tabs/gudang_dashboard_tab.dart';
import 'tabs/gudang_inbound_tab.dart';
import 'tabs/gudang_manage_stock_tab.dart';
import 'tabs/gudang_stock_tab.dart';
import 'tabs/gudang_suppliers_tab.dart';

class GudangMainPage extends StatefulWidget {
  final int initialIndex;

  const GudangMainPage({super.key, this.initialIndex = 0});

  @override
  State<GudangMainPage> createState() => _GudangMainPageState();
}

class _GudangMainPageState extends State<GudangMainPage> {
  late int _currentIndex;
  final GlobalKey<GudangDashboardTabState> _dashboardKey = GlobalKey<GudangDashboardTabState>();
  final GlobalKey<GudangStockTabState> _stockKey = GlobalKey<GudangStockTabState>();
  final GlobalKey<GudangInboundTabState> _inboundKey = GlobalKey<GudangInboundTabState>();
  final GlobalKey<GudangManageStockTabState> _manageStockKey = GlobalKey<GudangManageStockTabState>();

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
  }

  final Map<int, DateTime> _lastTabReloadAt = {};

  void _syncAllStockTabs() {
    _lastTabReloadAt.clear();
    _dashboardKey.currentState?.reload();
    _stockKey.currentState?.reload();
    _inboundKey.currentState?.reload();
  }

  void _onTabTapped(int index) {
    if (_currentIndex == index) return;
    setState(() {
      _currentIndex = index;
    });
    final now = DateTime.now();
    final last = _lastTabReloadAt[index];
    if (last != null && now.difference(last) < const Duration(seconds: 20)) {
      return;
    }
    _lastTabReloadAt[index] = now;
    if (index == 0) {
      _dashboardKey.currentState?.reload();
    } else if (index == 1) {
      _stockKey.currentState?.reload();
    } else if (index == 2) {
      _inboundKey.currentState?.reload();
    } else if (index == 3) {
      _manageStockKey.currentState?.reload();
    }
  }

  Widget _buildInboundDateTimeFilterMenu() {
    final inbound = _inboundKey.currentState;
    final hasActive = inbound?.hasActiveDateTimeFilter ?? false;
    final isToday = inbound?.isFilterTodayOnly ?? false;
    final isAll = inbound?.isFilterAllDates ?? true;

    return PopupMenuButton<String>(
      tooltip: 'Filter Tanggal & Jam Mutasi',
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          const Icon(Icons.filter_alt_outlined, color: Colors.white),
          if (hasActive)
            Positioned(
              right: -2,
              top: -2,
              child: Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  color: Colors.amberAccent,
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFE65100), width: 1.5),
                ),
              ),
            ),
        ],
      ),
      onSelected: (val) {
        final state = _inboundKey.currentState;
        if (state == null) return;
        if (val == 'combined') {
          state.pickDateTimeFilterCombined();
        } else if (val == 'date') {
          state.pickDateFilter();
        } else if (val == 'time') {
          state.pickTimeFilter();
        } else if (val == 'today') {
          state.setTodayFilter();
        } else if (val == 'all' || val == 'reset') {
          state.resetDateTimeFilter();
        }
      },
      itemBuilder: (ctx) => [
        const PopupMenuItem(
          value: 'combined',
          child: Row(
            children: [
              Icon(Icons.event_available_rounded, color: Color(0xFFE65100), size: 22),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Pilih Tanggal & Jam (1 Alur)',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    Text(
                      'DatePicker -> TimePicker berurutan',
                      style: TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem(
          value: 'date',
          child: Row(
            children: [
              Icon(Icons.calendar_month_rounded, color: Color(0xFF1976D2), size: 20),
              SizedBox(width: 12),
              Text('Pilih Tanggal Saja (DatePicker)', style: TextStyle(fontSize: 13)),
            ],
          ),
        ),
        const PopupMenuItem(
          value: 'time',
          child: Row(
            children: [
              Icon(Icons.schedule_rounded, color: Color(0xFF388E3C), size: 20),
              SizedBox(width: 12),
              Text('Pilih Jam Saja (TimePicker)', style: TextStyle(fontSize: 13)),
            ],
          ),
        ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: 'today',
          child: Row(
            children: [
              Icon(
                Icons.today_rounded,
                color: isToday ? const Color(0xFFE65100) : Colors.grey,
                size: 20,
              ),
              const SizedBox(width: 12),
              Text(
                'Hari Ini Saja',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isToday ? FontWeight.bold : FontWeight.normal,
                ),
              ),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'all',
          child: Row(
            children: [
              Icon(
                Icons.all_inclusive_rounded,
                color: isAll ? const Color(0xFFE65100) : Colors.grey,
                size: 20,
              ),
              const SizedBox(width: 12),
              Text(
                'Semua Mutasi',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isAll ? FontWeight.bold : FontWeight.normal,
                ),
              ),
            ],
          ),
        ),
        if (hasActive) ...[
          const PopupMenuDivider(),
          const PopupMenuItem(
            value: 'reset',
            child: Row(
              children: [
                Icon(Icons.filter_alt_off_rounded, color: Colors.red, size: 20),
                SizedBox(width: 12),
                Text(
                  'Reset Filter',
                  style: TextStyle(fontSize: 13, color: Colors.red, fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  void _confirmLogout() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: const Text('Keluar dari Akun?'),
        content: const Text('Apakah Anda yakin ingin logout dari akun Admin Gudang?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFE65100)),
            onPressed: () {
              Navigator.pop(ctx);
              AuthService().logout();
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(builder: (context) => const LoginPage()),
                (route) => false,
              );
            },
            child: const Text('Ya, Logout', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFFE65100),
        elevation: 0,
        foregroundColor: Colors.white,
        title: const AppTopBarTitle(roleName: 'Admin Gudang'),
        actions: [
          IconButton(
            tooltip: 'Peta Lokasi Koperasi & Supplier',
            icon: const Icon(Icons.map_outlined),
            onPressed: () => KoperasiMapPage.open(
              context,
              accentColor: const Color(0xFFE65100),
            ),
          ),
          IconButton(
            tooltip: 'Asisten AI (Gemini)',
            icon: const Icon(Icons.auto_awesome_rounded),
            onPressed: () => AiAssistantPage.open(
              context,
              role: 'ADMIN_GUDANG',
              accentColor: const Color(0xFFE65100),
            ),
          ),
          // ── TAB 2 (BARANG MASUK / MUTASI): FILTER TANGGAL & WAKTU ──────
          if (_currentIndex == 2) _buildInboundDateTimeFilterMenu(),

          // ── TAB 3 (KELOLA STOK): OPTION MENU (MASUK, KELUAR, LOGOUT) ───
          if (_currentIndex == 3)
            PopupMenuButton<String>(
              tooltip: 'Menu Opsi Stok',
              icon: const Icon(Icons.more_vert_rounded),
              color: Colors.white,
              surfaceTintColor: Colors.transparent,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              onSelected: (value) {
                if (value == 'stock_in') {
                  _manageStockKey.currentState?.openBatchStockIn();
                } else if (value == 'stock_out') {
                  _manageStockKey.currentState?.openBatchStockOut();
                } else if (value == 'logout') {
                  _confirmLogout();
                }
              },
              itemBuilder: (ctx) => const [
                PopupMenuItem<String>(
                  value: 'stock_in',
                  child: Row(
                    children: [
                      Icon(Icons.add_circle_outline_rounded, size: 20, color: Color(0xFF059669)),
                      SizedBox(width: 10),
                      Text(
                        'Stok Masuk',
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
                      ),
                    ],
                  ),
                ),
                PopupMenuItem<String>(
                  value: 'stock_out',
                  child: Row(
                    children: [
                      Icon(Icons.remove_circle_outline_rounded, size: 20, color: Color(0xFFE11D48)),
                      SizedBox(width: 10),
                      Text(
                        'Stok Keluar',
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
                      ),
                    ],
                  ),
                ),
                PopupMenuDivider(),
                PopupMenuItem<String>(
                  value: 'logout',
                  child: Row(
                    children: [
                      Icon(Icons.logout_rounded, size: 20, color: Color(0xFFD32F2F)),
                      SizedBox(width: 10),
                      Text(
                        'Logout',
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: Color(0xFFD32F2F)),
                      ),
                    ],
                  ),
                ),
              ],
            )
          else
            IconButton(
              tooltip: 'Keluar / Logout',
              icon: const Icon(Icons.logout_rounded),
              onPressed: _confirmLogout,
            ),
        ],
      ),
      body: SmoothIndexedStack(
        index: _currentIndex,
        children: [
          GudangDashboardTab(key: _dashboardKey, onNavigateTab: _onTabTapped),
          GudangStockTab(key: _stockKey),
          GudangInboundTab(
            key: _inboundKey,
            onFilterChanged: () {
              if (mounted) setState(() {});
            },
          ),
          GudangManageStockTab(key: _manageStockKey, onStockChanged: _syncAllStockTabs),
          const GudangSuppliersTab(),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.07),
              blurRadius: 10,
              offset: const Offset(0, -3),
            ),
          ],
        ),
        child: NavigationBarTheme(
          data: NavigationBarThemeData(
            height: 68,
            backgroundColor: Colors.white,
            indicatorColor: Colors.transparent,
            labelTextStyle: WidgetStateProperty.resolveWith<TextStyle>((states) {
              if (states.contains(WidgetState.selected)) {
                return const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFFE65100),
                );
              }
              return TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: Colors.grey.shade600,
              );
            }),
            iconTheme: WidgetStateProperty.resolveWith<IconThemeData>((states) {
              if (states.contains(WidgetState.selected)) {
                return const IconThemeData(
                  color: Color(0xFFE65100),
                  size: 24,
                );
              }
              return IconThemeData(
                color: Colors.grey.shade600,
                size: 24,
              );
            }),
          ),
          child: NavigationBar(
            selectedIndex: _currentIndex,
            onDestinationSelected: _onTabTapped,
            animationDuration: const Duration(milliseconds: 300),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.dashboard_outlined),
                selectedIcon: Icon(Icons.dashboard_rounded),
                label: 'Dashboard',
                tooltip: 'Dashboard Gudang',
              ),
              NavigationDestination(
                icon: Icon(Icons.inventory_2_outlined),
                selectedIcon: Icon(Icons.inventory_2_rounded),
                label: 'Stok Barang',
                tooltip: 'Katalog Stok & Opname',
              ),
              NavigationDestination(
                icon: Icon(Icons.swap_vert_outlined),
                selectedIcon: Icon(Icons.swap_vert_rounded),
                label: 'Barang Masuk',
                tooltip: 'Riwayat Mutasi Stok',
              ),
              NavigationDestination(
                icon: Icon(Icons.tune_outlined),
                selectedIcon: Icon(Icons.tune_rounded),
                label: 'Kelola Stok',
                tooltip: 'Atur Barang Masuk, Keluar & Opname',
              ),
              NavigationDestination(
                icon: Icon(Icons.local_shipping_outlined),
                selectedIcon: Icon(Icons.local_shipping_rounded),
                label: 'Supplier',
                tooltip: 'Manajemen Rekanan Supplier',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
