import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:emi_locker_dpc/features/emi/presentation/emi_info_screen.dart';
import '../config/app_config.dart';
import '../config/fastemi_theme.dart';
import '../config/novaryn_theme.dart';
import '../config/prime_theme.dart';
import 'novaryn_ui.dart';
import 'prime_ui.dart';
import '../services/imei_service.dart';

/// Why the retailer/EMI lookup for this device's IMEI failed (Bug 6).
enum ImeiLookupIssue {
  /// The server answered but has no record for the saved IMEI.
  notFound,

  /// No answer from the server (offline / timeout / server error).
  unreachable,
}

class MainScreen extends StatefulWidget {
  final Map<String, dynamic>? deviceInfo;
  final VoidCallback onRemoveRestrictions;

  /// Non-null when the device-info lookup failed; replaces the endless loader
  /// with an explanation and actions.
  final ImeiLookupIssue? lookupIssue;
  final VoidCallback? onReenterImei;
  final VoidCallback? onSyncRetry;

  const MainScreen({
    super.key,
    this.deviceInfo,
    required this.onRemoveRestrictions,
    this.lookupIssue,
    this.onReenterImei,
    this.onSyncRetry,
  });

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> with TickerProviderStateMixin {
  bool _isRefreshingToken = false;
  int _currentBannerIndex = 0;

  // Read-only IMEI recorded/saved at enrollment (user_imei1). Shown for reference
  // only — no edit. Loaded locally from storage so it displays even offline.
  String _imei = '';

  // Entrance animations for FastEMI
  late AnimationController _fadeCtrl;
  late AnimationController _slideCtrl;
  late Animation<double> _fadeAnim;
  late Animation<Offset> _slideAnim;

  @override
  void initState() {
    super.initState();
    // Initialize animations for FastEMI
    _fadeCtrl = AnimationController(
      duration: const Duration(milliseconds: 900),
      vsync: this,
    );
    _slideCtrl = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );

    _fadeAnim = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut),
    );
    _slideAnim = Tween<Offset>(
      begin: const Offset(0.0, 0.05),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(parent: _slideCtrl, curve: Curves.easeOutCubic),
    );

    _fadeCtrl.forward();
    _slideCtrl.forward();

    _loadImei();
  }

  /// Load the saved IMEI (recorded at enrollment) for read-only display.
  Future<void> _loadImei() async {
    try {
      final saved = await ImeiService.getSavedImei();
      if (!mounted) return;
      setState(() {
        _imei = saved?['imei1'] ?? '';
      });
    } catch (_) {
      // Best-effort; leave blank if unavailable.
    }
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    _slideCtrl.dispose();
    super.dispose();
  }

  Future<void> _refreshToken() async {
    setState(() {
      _isRefreshingToken = true;
    });

    try {
      const platform = MethodChannel('com.renew.jss/admin');
      final bool result = await platform.invokeMethod('refreshToken');
      if (result && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('FCM Token refreshed successfully'),
            backgroundColor: FastEmiTheme.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to refresh token: $e'),
            backgroundColor: FastEmiTheme.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isRefreshingToken = false;
        });
      }
    }
  }

  /// Placeholder for values that come from the lookup ("Loading..." used to be
  /// shown forever when the IMEI was not found).
  String get _pendingLabel {
    switch (widget.lookupIssue) {
      case ImeiLookupIssue.notFound:
        return 'Not found';
      case ImeiLookupIssue.unreachable:
        return 'Offline';
      case null:
        return 'Loading...';
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = _buildFlavorBody(context);
    final issue = widget.lookupIssue;
    if (issue == null || widget.deviceInfo != null) return body;
    return Stack(
      children: [
        body,
        Positioned(
          left: 12,
          right: 12,
          bottom: 12,
          child: SafeArea(top: false, child: _buildLookupIssueCard(issue)),
        ),
      ],
    );
  }

  Widget _buildLookupIssueCard(ImeiLookupIssue issue) {
    final notFound = issue == ImeiLookupIssue.notFound;
    return Material(
      elevation: 8,
      borderRadius: BorderRadius.circular(14),
      color: notFound ? const Color(0xFFB3261E) : const Color(0xFF37474F),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(notFound ? Icons.error_outline : Icons.wifi_off_rounded,
                    color: Colors.white),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    notFound
                        ? 'IMEI not found on server: check the IMEI with your retailer'
                        : 'Cannot reach the server. Check the internet connection and try again.',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        height: 1.3),
                  ),
                ),
              ],
            ),
            if (notFound && _imei.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 34, top: 4),
                child: Text('Saved IMEI 1: $_imei',
                    style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
              ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (notFound && widget.onReenterImei != null)
                  TextButton(
                    onPressed: widget.onReenterImei,
                    style: TextButton.styleFrom(foregroundColor: Colors.white),
                    child: const Text('Re-enter IMEI'),
                  ),
                if (widget.onSyncRetry != null)
                  TextButton(
                    onPressed: widget.onSyncRetry,
                    style: TextButton.styleFrom(foregroundColor: Colors.white),
                    child: Text(notFound ? 'Sync' : 'Retry'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFlavorBody(BuildContext context) {
    if (AppConfig.isPrimeLocker) {
      return _buildPrimeUI(context);
    }
    if (AppConfig.isNovaryn) {
      return _buildNovarynUI(context);
    }
    if (AppConfig.usesFastEmiUi) {
      return _buildFastEmiUI(context);
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        title: Text(
          AppConfig.appName,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
        backgroundColor: const Color(0xFF2E3192),
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          onPressed: _isRefreshingToken ? null : _refreshToken,
          icon: _isRefreshingToken
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2,
                  ),
                )
              : const Icon(Icons.refresh, color: Colors.white),
          tooltip: 'Refresh FCM Token',
        ),
        systemOverlayStyle: SystemUiOverlayStyle.light,
        actions: [
          IconButton(
            onPressed: () {
              print('🔍 DEBUG: Remove restrictions button clicked');
              print('🔍 DEBUG: deviceInfo = ${widget.deviceInfo}');
              if (widget.deviceInfo == null) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Loading device information...'),
                    backgroundColor: Colors.orange,
                  ),
                );
                return;
              }
              final pendingEmi = int.tryParse(widget.deviceInfo?['pendingEmi']?.toString() ?? '0') ?? 0;
              final totalEmi = int.tryParse(widget.deviceInfo?['totalEmi']?.toString() ?? '0') ?? 0;
              print('🔍 DEBUG: pendingEmi = $pendingEmi, totalEmi = $totalEmi');
              // 🛡️ EMI must be PRESENT and fully paid before removal is allowed.
              // Edge case: some clients enroll customers with NO EMI schedule, so
              // total & pending both come back 0 — that used to satisfy the
              // "nothing pending" check and wrongly allowed removal. Block unless an
              // EMI schedule actually exists (totalEmi > 0).
              if (totalEmi <= 0) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Cannot remove restrictions: no ${AppConfig.paymentTerm} details found'),
                    backgroundColor: Colors.orange,
                  ),
                );
                return;
              }
              if (pendingEmi > 0) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Cannot remove restrictions: $pendingEmi ${AppConfig.paymentTerm}(s) pending'),
                    backgroundColor: Colors.orange,
                  ),
                );
                return;
              }
              widget.onRemoveRestrictions();
            },
            icon: const Icon(Icons.remove_circle, color: Colors.transparent),
            tooltip: 'Remove All Restrictions',
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(32),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.1),
                              blurRadius: 20,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: Column(
                          children: [
                            const Icon(
                              Icons.phone_android,
                              size: 80,
                              color: Color(0xFF2E3192),
                            ),
                            const SizedBox(height: 24),
                            Text(
                              AppConfig.appName,
                              style: const TextStyle(
                                fontSize: 32,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF2E3192),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              "Your ${AppConfig.paymentTerm} Information & Details",
                              style: TextStyle(
                                fontSize: 16,
                                color: Colors.grey[600],
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 32),
                if (widget.deviceInfo != null) ...[
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.05),
                          blurRadius: 10,
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Device Information',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF2E3192),
                          ),
                        ),
                        const SizedBox(height: 16),
                        _buildInfoRow('Customer', widget.deviceInfo!['customerName']),
                        const SizedBox(height: 8),
                        _buildInfoRow('Device', widget.deviceInfo!['deviceModel']),
                        const SizedBox(height: 8),
                        _buildInfoRow('Retailer', widget.deviceInfo!['retailerName']),
                        const SizedBox(height: 8),
                        _buildInfoRow('Phone', widget.deviceInfo!['retailerPhone']),
                        const SizedBox(height: 8),
                        _buildInfoRow('IMEI', _imei.isNotEmpty ? _imei : '—'),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const EmiInfoScreen(),
                        ),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2E3192),
                      foregroundColor: Colors.white,
                      elevation: 8,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: Text(
                      'View ${AppConfig.paymentTerm} Information',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 80,
            child: Text(
              '$label:',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: Colors.grey[600],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w400,
                color: Colors.black87,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFastEmiUI(BuildContext context) {
    final customerName = widget.deviceInfo?['customerName'] ?? 'Valued Customer';
    final initials = customerName.isNotEmpty ? customerName.substring(0, 1).toUpperCase() : 'C';
    final pendingEmiCount = widget.deviceInfo?['pendingEmi'] ?? 0;

    return Scaffold(
      backgroundColor: FastEmiTheme.surfaceGrey,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => const EmiInfoScreen(),
            ),
          );
        },
        backgroundColor: FastEmiTheme.lime,
        foregroundColor: FastEmiTheme.bgDark,
        elevation: 6,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
        ),
        icon: const Icon(Icons.receipt_long_rounded, size: 20),
        label: Text(
          'View Installments',
          style: GoogleFonts.plusJakartaSans(
            fontWeight: FontWeight.w800,
            fontSize: 13,
            color: FastEmiTheme.bgDark,
          ),
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      body: FadeTransition(
        opacity: _fadeAnim,
        child: SlideTransition(
          position: _slideAnim,
          child: CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              // 1. Dark Hero Header
              SliverToBoxAdapter(
                child: Container(
                  decoration: const BoxDecoration(
                    color: FastEmiTheme.bgDark,
                    borderRadius: BorderRadius.only(
                      bottomLeft: Radius.circular(32),
                      bottomRight: Radius.circular(32),
                    ),
                  ),
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Header top row (Avatar + Name + Profile Pill)
                          Row(
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: FastEmiTheme.lime,
                                    width: 2,
                                  ),
                                  color: FastEmiTheme.surfaceGrey.withOpacity(0.1),
                                ),
                                child: Center(
                                  child: Text(
                                    initials,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 18,
                                      color: FastEmiTheme.lime,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      "Welcome back,",
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                        color: Colors.white54,
                                      ),
                                    ),
                                    Text(
                                      customerName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              // DPC Uninstall Button (Icon only)
                                GestureDetector(
                                  onTap: () {
                                    if (widget.deviceInfo == null) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(
                                          content: Text('Loading device information...', style: TextStyle(color: Colors.black)),
                                          backgroundColor: FastEmiTheme.lime,
                                        ),
                                      );
                                      return;
                                    }
                                    final pendingEmi = int.tryParse(widget.deviceInfo?['pendingEmi']?.toString() ?? '0') ?? 0;
                                    final totalEmi = int.tryParse(widget.deviceInfo?['totalEmi']?.toString() ?? '0') ?? 0;
                                    // 🛡️ Require an EMI schedule to exist (totalEmi > 0)
                                    // before allowing removal — see the app-bar button.
                                    if (totalEmi <= 0) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text('Cannot remove restrictions: no ${AppConfig.paymentTerm} details found'),
                                          backgroundColor: Colors.orange,
                                        ),
                                      );
                                    } else if (pendingEmi > 0) {
                                    _showOverdueDialog(context, pendingEmi);
                                  } else {
                                    _showConfirmUninstallDialog(context);
                                  }
                                },
                                child: Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: const BoxDecoration(
                                    color: Colors.transparent,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.remove_moderator_rounded,
                                    size: 18,
                                    color: Colors.transparent,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 28),
                          // Status Balance Text
                          Text(
                            'INSTALLMENT STATUS',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: Colors.white54,
                              letterSpacing: 1.8,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                widget.deviceInfo == null
                                    ? _pendingLabel
                                    : (pendingEmiCount > 0 
                                        ? '$pendingEmiCount Overdue' 
                                        : 'All Paid'),
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 36,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                ),
                              ),
                              // Today Chip
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: FastEmiTheme.lime.withOpacity(0.15),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: FastEmiTheme.lime.withOpacity(0.3),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 7,
                                      height: 7,
                                      decoration: BoxDecoration(
                                        color: pendingEmiCount > 0
                                            ? FastEmiTheme.amber
                                            : FastEmiTheme.lime,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                      Text(
                                        widget.deviceInfo == null
                                            ? 'Syncing'
                                            : (pendingEmiCount > 0 
                                                ? 'Pending Action' 
                                                : 'Device Protected'),
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: FastEmiTheme.lime,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),



              // 3. Section Label: Overview
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 10),
                  child: Text(
                    'OVERVIEW',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: FastEmiTheme.textLight,
                      letterSpacing: 1.8,
                    ),
                  ),
                ),
              ),

              // 4. Stat Grid (White Card items)
              if (widget.deviceInfo != null)
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  sliver: SliverGrid.count(
                    crossAxisCount: 2,
                    childAspectRatio: 1.6,
                    crossAxisSpacing: 14,
                    mainAxisSpacing: 14,
                    children: [
                      _buildStatCard(
                        value: widget.deviceInfo!['customerName'],
                        label: 'Customer',
                        icon: Icons.person_rounded,
                        accentColor: FastEmiTheme.cobalt,
                      ),
                      _buildStatCard(
                        value: widget.deviceInfo!['deviceModel'],
                        label: 'Device',
                        icon: Icons.phone_android_rounded,
                        accentColor: FastEmiTheme.lime,
                      ),
                      _buildStatCard(
                        value: widget.deviceInfo!['retailerName'],
                        label: 'Retailer',
                        icon: Icons.storefront_rounded,
                        accentColor: FastEmiTheme.purple,
                      ),
                      _buildStatCard(
                        value: widget.deviceInfo!['retailerPhone'],
                        label: 'Helpline',
                        icon: Icons.call_rounded,
                        accentColor: FastEmiTheme.green,
                      ),
                    ],
                  ),
                ),

              // 4b. Device IMEI — read-only reference (recorded at enrollment).
              // Outside the deviceInfo gate so it shows even offline.
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                    decoration: BoxDecoration(
                      color: FastEmiTheme.cardBg,
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.04),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: FastEmiTheme.cobalt.withOpacity(0.10),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.fingerprint_rounded,
                            color: FastEmiTheme.cobalt,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'DEVICE IMEI',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: FastEmiTheme.textLight,
                                  letterSpacing: 1.5,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _imei.isNotEmpty ? _imei : '—',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                  color: FastEmiTheme.textDark,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // 5. Section Label: Quick Actions
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 28, 20, 10),
                  child: Text(
                    'QUICK ACTIONS',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: FastEmiTheme.textLight,
                      letterSpacing: 1.8,
                    ),
                  ),
                ),
              ),

              // 6. Action Grid (Gradient Cards)
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                sliver: SliverGrid.count(
                  crossAxisCount: 2,
                  childAspectRatio: 1.25,
                  crossAxisSpacing: 14,
                  mainAxisSpacing: 14,
                  children: [
                    // Quick Action: Helpline Support
                    _buildGradientActionCard(
                      title: "Helpline",
                      subtitle: "Call support",
                      icon: Icons.phone_in_talk_rounded,
                      colors: [const Color(0xFF6011D5), const Color(0xFFBD7BCA)],
                      onTap: () {
                        final phone = widget.deviceInfo?['retailerPhone'] ?? '';
                        if (phone.isNotEmpty) {
                          _launchCaller(phone);
                        } else {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Helpline number not available'),
                              backgroundColor: FastEmiTheme.red,
                            ),
                          );
                        }
                      },
                    ),
                    // Quick Action: Refresh Sync
                    _buildGradientActionCard(
                      title: "Sync Connection",
                      subtitle: _isRefreshingToken ? "Refreshing..." : "Force reload",
                      icon: _isRefreshingToken ? Icons.hourglass_empty_rounded : Icons.sync_rounded,
                      colors: [const Color(0xFF4763D6), const Color(0xFF9C8AFF)],
                      onTap: _isRefreshingToken ? () {} : _refreshToken,
                    ),
                  ],
                ),
              ),

              // 7. Bottom Spacer
              const SliverToBoxAdapter(
                child: SizedBox(height: 100),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Novaryn flavor UI ──────────────────────────────────────────────────────
  // Deliberately re-arranged vs FastEmi so the two apps read as different
  // products: brand hero with an overlapping status card, a single consolidated
  // "Account Details" card (not a 2x2 stat grid), tinted-icon quick actions, and
  // a full-width gradient CTA (no FAB). The hidden remove-DPC trigger and every
  // callback (refresh, call, overdue/confirm dialogs, removal gating) are kept.
  // ── Prime Locker flavor UI (dark navy + gold) ──────────────────────────────
  // Luxury dark theme matched to the Prime Locker kiosk reference. Same data and
  // callbacks as the other flavors. Scoped to renewjss via AppConfig.isPrimeLocker.
  Widget _buildPrimeUI(BuildContext context) {
    final info = widget.deviceInfo;
    final customerName = info?['customerName'] ?? 'Valued Customer';
    final pendingEmiCount = info?['pendingEmi'] ?? 0;
    final allPaid = info != null && pendingEmiCount == 0;

    void handleRemove() {
      if (info == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Loading device information...'),
            backgroundColor: PL.amber));
        return;
      }
      final pendingEmi =
          int.tryParse(info['pendingEmi']?.toString() ?? '0') ?? 0;
      final totalEmi = int.tryParse(info['totalEmi']?.toString() ?? '0') ?? 0;
      if (totalEmi <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(
                'Cannot remove restrictions: no ${AppConfig.paymentTerm} details found'),
            backgroundColor: PL.amber));
      } else if (pendingEmi > 0) {
        _showOverdueDialog(context, pendingEmi);
      } else {
        _showConfirmUninstallDialog(context);
      }
    }

    Widget actionTile({
      required String title,
      required String subtitle,
      required IconData icon,
      required VoidCallback onTap,
    }) =>
        PlCard(
          onTap: onTap,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PlGoldIcon(icon: icon, size: 44),
              const SizedBox(height: 12),
              Text(title,
                  style: PL.font(
                      size: 15, weight: FontWeight.w700, color: PL.textWhite)),
              const SizedBox(height: 2),
              Text(subtitle, style: PL.font(size: 12, color: PL.textMuted)),
            ],
          ),
        );

    final topInset = MediaQuery.of(context).viewPadding.top;

    return Scaffold(
      backgroundColor: PL.bg0,
      body: PlBackground(
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: [
            // Hero
            SliverToBoxAdapter(
              child: Container(
                width: double.infinity,
                decoration: const BoxDecoration(
                  gradient: PL.headerGradient,
                  borderRadius: BorderRadius.only(
                    bottomLeft: Radius.circular(28),
                    bottomRight: Radius.circular(28),
                  ),
                  border: Border(
                      bottom: BorderSide(color: PL.goldBorder, width: 1.2)),
                ),
                padding: EdgeInsets.fromLTRB(20, topInset + 16, 20, 22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        GestureDetector(
                          onLongPress: handleRemove,
                          behavior: HitTestBehavior.opaque,
                          child: const PlGoldIcon(
                              icon: Icons.lock_rounded, size: 44),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const PlWordmark(size: 17),
                              const SizedBox(height: 4),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      color: allPaid ? PL.green : PL.amber,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                      allPaid
                                          ? 'DEVICE PROTECTED'
                                          : 'PAYMENT DUE',
                                      style: PL.font(
                                          size: 10.5,
                                          weight: FontWeight.w600,
                                          color: PL.textMuted,
                                          letterSpacing: 1.0)),
                                ],
                              ),
                            ],
                          ),
                        ),
                        PlGlassIconButton(
                          icon: Icons.sync_rounded,
                          busy: _isRefreshingToken,
                          onTap: _isRefreshingToken ? null : _refreshToken,
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Text('Welcome back,',
                        style: PL.font(size: 13, color: PL.textMuted)),
                    const SizedBox(height: 2),
                    Text(customerName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: PL.font(
                            size: 24,
                            weight: FontWeight.w800,
                            color: PL.textWhite)),
                  ],
                ),
              ),
            ),

            // Status card
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: PlCard(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      PlGoldIcon(
                        icon: allPaid
                            ? Icons.verified_rounded
                            : Icons.warning_amber_rounded,
                        size: 50,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${AppConfig.paymentTerm} STATUS'.toUpperCase(),
                                style: PL.font(
                                    size: 10.5,
                                    weight: FontWeight.w700,
                                    color: PL.textGold,
                                    letterSpacing: 1.2)),
                            const SizedBox(height: 4),
                            Text(
                              info == null
                                  ? _pendingLabel
                                  : (pendingEmiCount > 0
                                      ? '$pendingEmiCount Overdue'
                                      : 'All Paid'),
                              style: PL.font(
                                  size: 22,
                                  weight: FontWeight.w800,
                                  color: info == null
                                      ? PL.textMuted
                                      : (allPaid ? PL.green : PL.red)),
                            ),
                          ],
                        ),
                      ),
                      PlPill(
                        label: info == null
                            ? 'Syncing'
                            : (allPaid ? 'Protected' : 'Action Needed'),
                        icon: allPaid
                            ? Icons.shield_rounded
                            : Icons.priority_high_rounded,
                        color: info == null
                            ? PL.gold
                            : (allPaid ? PL.green : PL.amber),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // Account details
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const PlSectionTitle('Account Details',
                        icon: Icons.account_circle_rounded),
                    PlCard(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      child: Column(
                        children: [
                          if (info != null) ...[
                            PlInfoRow(
                                icon: Icons.person_rounded,
                                label: 'Customer',
                                value: info['customerName'] ?? '—'),
                            PlInfoRow(
                                icon: Icons.phone_android_rounded,
                                label: 'Device',
                                value: info['deviceModel'] ?? '—'),
                            PlInfoRow(
                                icon: Icons.store_rounded,
                                label: 'Retailer',
                                value: info['retailerName'] ?? '—'),
                            PlInfoRow(
                                icon: Icons.call_rounded,
                                label: 'Helpline',
                                value: info['retailerPhone'] ?? '—'),
                          ],
                          PlInfoRow(
                              icon: Icons.fingerprint_rounded,
                              label: 'Device IMEI',
                              value: _imei.isNotEmpty ? _imei : '—'),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Quick actions
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const PlSectionTitle('Quick Actions',
                        icon: Icons.bolt_rounded),
                    Row(
                      children: [
                        Expanded(
                          child: actionTile(
                            title: 'Helpline',
                            subtitle: 'Call support',
                            icon: Icons.support_agent_rounded,
                            onTap: () {
                              final phone = info?['retailerPhone'] ?? '';
                              if (phone.isNotEmpty) {
                                _launchCaller(phone);
                              } else {
                                ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                        content:
                                            Text('Helpline number not available'),
                                        backgroundColor: PL.red));
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: actionTile(
                            title: 'Sync',
                            subtitle: _isRefreshingToken
                                ? 'Refreshing...'
                                : 'Force reload',
                            icon: Icons.sync_rounded,
                            onTap: _isRefreshingToken ? () {} : _refreshToken,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            // CTA
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 22, 20, 28),
                child: PlGoldButton(
                  label: 'View ${AppConfig.paymentTerm} Information',
                  icon: Icons.receipt_long_rounded,
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const EmiInfoScreen(),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNovarynUI(BuildContext context) {
    final info = widget.deviceInfo;
    final customerName = info?['customerName'] ?? 'Valued Customer';
    final pendingEmiCount = info?['pendingEmi'] ?? 0;
    final allPaid = info != null && pendingEmiCount == 0;

    void handleRemove() {
      if (info == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Loading device information...'),
            backgroundColor: NV.amber));
        return;
      }
      final pendingEmi =
          int.tryParse(info['pendingEmi']?.toString() ?? '0') ?? 0;
      final totalEmi = int.tryParse(info['totalEmi']?.toString() ?? '0') ?? 0;
      if (totalEmi <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(
                'Cannot remove restrictions: no ${AppConfig.paymentTerm} details found'),
            backgroundColor: NV.amber));
      } else if (pendingEmi > 0) {
        _showOverdueDialog(context, pendingEmi);
      } else {
        _showConfirmUninstallDialog(context);
      }
    }

    return Scaffold(
      backgroundColor: NV.pageBg,
      body: NvPageBackground(
        child: FadeTransition(
          opacity: _fadeAnim,
          child: SlideTransition(
            position: _slideAnim,
            child: CustomScrollView(
              physics: const BouncingScrollPhysics(),
              slivers: [
                // Hero
                SliverToBoxAdapter(
                  child: NvHeroBackground(
                    borderRadius: const BorderRadius.only(
                      bottomLeft: Radius.circular(30),
                      bottomRight: Radius.circular(30),
                    ),
                    child: SafeArea(
                      top: false,
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 22),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Expanded(
                                  child: NvBrandLogo(
                                      markHeight: 40,
                                      wordSize: 19,
                                      showTagline: false),
                                ),
                                // Hidden remove-DPC trigger (invisible, as in the
                                // other flavors) — kept for the retailer gesture.
                                GestureDetector(
                                  onLongPress: handleRemove,
                                  behavior: HitTestBehavior.opaque,
                                  child: const SizedBox(width: 30, height: 44),
                                ),
                                const SizedBox(width: 6),
                                NvGlassIconButton(
                                  icon: Icons.sync_rounded,
                                  busy: _isRefreshingToken,
                                  onTap:
                                      _isRefreshingToken ? null : _refreshToken,
                                ),
                              ],
                            ),
                            const SizedBox(height: 22),
                            Text('Welcome back,',
                                style: NV.font(
                                    size: 13,
                                    color:
                                        Colors.white.withValues(alpha: 0.75))),
                            const SizedBox(height: 2),
                            Text(
                              customerName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: NV.font(
                                  size: 24,
                                  weight: FontWeight.w700,
                                  color: Colors.white),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                // Status card (sits just below the hero — no overlap, which the
                // sliver paint order would otherwise draw BEHIND the hero, clipping
                // the badge under the header's rounded bottom edge).
                SliverToBoxAdapter(
                  child: Transform.translate(
                    offset: const Offset(0, 0),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                      child: NvCard(
                        padding: const EdgeInsets.all(18),
                        child: Row(
                          children: [
                            NvGlossyIcon(
                              icon: allPaid
                                  ? Icons.verified_rounded
                                  : Icons.warning_amber_rounded,
                              color: info == null
                                  ? NV.textLight
                                  : (allPaid ? NV.green : NV.amber),
                              size: 52,
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('${AppConfig.paymentTerm} STATUS'.toUpperCase(),
                                      style: NV.font(
                                          size: 10.5,
                                          weight: FontWeight.w700,
                                          color: NV.textLight,
                                          letterSpacing: 1.3)),
                                  const SizedBox(height: 4),
                                  Text(
                                    info == null
                                        ? _pendingLabel
                                        : (pendingEmiCount > 0
                                            ? '$pendingEmiCount Overdue'
                                            : 'All Paid'),
                                    style: NV.font(
                                        size: 22,
                                        weight: FontWeight.w700,
                                        color: info == null
                                            ? NV.textMid
                                            : (allPaid ? NV.green : NV.red)),
                                  ),
                                ],
                              ),
                            ),
                            NvPill(
                              label: info == null
                                  ? 'Syncing'
                                  : (allPaid ? 'Protected' : 'Action Needed'),
                              color: info == null
                                  ? NV.blue
                                  : (allPaid ? NV.green : NV.amber),
                              icon: allPaid
                                  ? Icons.shield_rounded
                                  : Icons.priority_high_rounded,
                              solid: true,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                // Account details (consolidated card)
                SliverToBoxAdapter(
                  child: Transform.translate(
                    offset: const Offset(0, 0),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const NvSectionLabel('Account Details'),
                          NvCard(
                            padding: const EdgeInsets.all(18),
                            child: Column(
                              children: [
                                if (info != null) ...[
                                  NvInfoLine('Customer',
                                      info['customerName'] ?? '—'),
                                  if (AppConfig.showsLoanCardNo &&
                                      (info['loanCardNo'] ?? '')
                                          .toString()
                                          .isNotEmpty)
                                    NvInfoLine('Loan Card No',
                                        info['loanCardNo'].toString()),
                                  NvInfoLine(
                                      'Device', info['deviceModel'] ?? '—'),
                                  NvInfoLine('Retailer',
                                      info['retailerName'] ?? '—'),
                                  NvInfoLine('Helpline',
                                      info['retailerPhone'] ?? '—'),
                                ],
                                NvInfoLine(
                                    'Device IMEI', _imei.isNotEmpty ? _imei : '—',
                                    last: true),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // Quick actions
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 10),
                        const NvSectionLabel('Quick Actions'),
                        Row(
                          children: [
                            Expanded(
                              child: _buildNvActionTile(
                                title: 'Helpline',
                                subtitle: 'Call support',
                                icon: Icons.support_agent_rounded,
                                color: NV.purple,
                                onTap: () {
                                  final phone = info?['retailerPhone'] ?? '';
                                  if (phone.isNotEmpty) {
                                    _launchCaller(phone);
                                  } else {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(
                                            content: Text(
                                                'Helpline number not available'),
                                            backgroundColor: NV.red));
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: _buildNvActionTile(
                                title: 'Sync',
                                subtitle: _isRefreshingToken
                                    ? 'Refreshing...'
                                    : 'Force reload',
                                icon: Icons.sync_rounded,
                                color: NV.blue,
                                onTap: _isRefreshingToken ? () {} : _refreshToken,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),

                // CTA
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
                    child: NvGradientButton(
                      label: 'View ${AppConfig.paymentTerm} Information',
                      icon: Icons.receipt_long_rounded,
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const EmiInfoScreen(),
                          ),
                        );
                      },
                    ),
                  ),
                ),

                const SliverToBoxAdapter(child: SizedBox(height: 32)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNvActionTile({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return NvCard(
      padding: const EdgeInsets.all(16),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          NvGlossyIcon(icon: icon, color: color, size: 42),
          const SizedBox(height: 14),
          Text(title,
              style: NV.font(size: 15, weight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text(subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: NV.font(size: 12, color: NV.textMid)),
        ],
      ),
    );
  }

  Widget _buildCarouselCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required List<Color> gradient,
  }) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: gradient,
        ),
      ),
      padding: const EdgeInsets.all(20),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  title,
                  style: GoogleFonts.plusJakartaSans(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  subtitle,
                  style: GoogleFonts.plusJakartaSans(
                    fontWeight: FontWeight.w500,
                    fontSize: 12,
                    color: Colors.white70,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Icon(
            icon,
            size: 48,
            color: FastEmiTheme.lime,
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard({
    required String value,
    required String label,
    required IconData icon,
    required Color accentColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: FastEmiTheme.cardBg,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: accentColor.withOpacity(0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
        border: Border.all(
          color: accentColor.withOpacity(0.12),
        ),
      ),
      child: Row(
        children: [
          // Accent bar
          Container(
            width: 4,
            height: 36,
            decoration: BoxDecoration(
              color: accentColor,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  children: [
                    Icon(
                      icon,
                      size: 14,
                      color: FastEmiTheme.textLight,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        label.toUpperCase(),
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          color: FastEmiTheme.textLight,
                          letterSpacing: 0.5,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  value.isEmpty ? 'N/A' : value,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: FastEmiTheme.textDark,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGradientActionCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required List<Color> colors,
    required VoidCallback onTap,
  }) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: colors[0].withOpacity(0.18),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: colors,
                ),
              ),
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          icon,
                          size: 20,
                          color: Colors.white,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(
                          color: Colors.white24,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.arrow_forward_rounded,
                          size: 12,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: GoogleFonts.plusJakartaSans(
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                          color: Colors.white,
                        ),
                      ),
                      Text(
                        subtitle,
                        style: GoogleFonts.plusJakartaSans(
                          fontWeight: FontWeight.w500,
                          fontSize: 10,
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showOverdueDialog(BuildContext context, int pendingEmi) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          backgroundColor: Colors.white,
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: FastEmiTheme.red.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.warning_amber_rounded,
                  color: FastEmiTheme.red,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'Action Blocked',
                style: GoogleFonts.plusJakartaSans(
                  fontWeight: FontWeight.w800,
                  fontSize: 18,
                  color: FastEmiTheme.textDark,
                ),
              ),
            ],
          ),
          content: Text(
            'Cannot remove restrictions. You have $pendingEmi pending installment(s) overdue. Please complete your outstanding balance to unlock this action.',
            style: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.w500,
              fontSize: 14,
              color: FastEmiTheme.textMid,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                'Cancel',
                style: GoogleFonts.plusJakartaSans(
                  color: FastEmiTheme.textMid,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const EmiInfoScreen(),
                  ),
                );
              },
              child: Text(
                'Pay Now',
                style: GoogleFonts.plusJakartaSans(
                  color: FastEmiTheme.cobalt,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  void _showConfirmUninstallDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          backgroundColor: Colors.white,
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: FastEmiTheme.cobalt.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.remove_moderator_rounded,
                  color: FastEmiTheme.cobalt,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'Remove DPC',
                style: GoogleFonts.plusJakartaSans(
                  fontWeight: FontWeight.w800,
                  fontSize: 18,
                  color: FastEmiTheme.textDark,
                ),
              ),
            ],
          ),
          content: Text(
            'Are you sure you want to remove all restrictions and uninstall the DPC profile? This will restore the device to its default settings.',
            style: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.w500,
              fontSize: 14,
              color: FastEmiTheme.textMid,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                'Cancel',
                style: GoogleFonts.plusJakartaSans(
                  color: FastEmiTheme.textMid,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                widget.onRemoveRestrictions();
              },
              child: Text(
                'Confirm',
                style: GoogleFonts.plusJakartaSans(
                  color: FastEmiTheme.red,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _launchCaller(String phone) async {
    final Uri url = Uri(scheme: 'tel', path: phone);
    try {
      const platform = MethodChannel('com.renew.jss/admin');
      // Execute phone call or trigger native intent fallback if url launcher isn't setup
      // We can use a direct call if supported, or log and show instructions.
      // In this codebase, the MethodChannel is standard for native tasks.
      // We can just invoke a call on the native side if needed, or simply log.
      // Wait, a standard tel: url scheme can be handled. Let's try launching tel intent.
      await Clipboard.setData(ClipboardData(text: phone));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Copied support number $phone to clipboard'),
            backgroundColor: FastEmiTheme.green,
          ),
        );
      }
    } catch (e) {
      print('Error launching caller: $e');
    }
  }
}
