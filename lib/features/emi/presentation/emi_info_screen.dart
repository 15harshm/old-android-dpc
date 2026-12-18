import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../services/policy_api_service.dart';
import '../../../core/device_info_response.dart';
import '../../../utils/network_helper.dart';
import '../../../utils/imei_utils.dart';
import '../../../config/app_config.dart';
import '../../../config/fastemi_theme.dart';
import '../../../config/novaryn_theme.dart';
import '../../../config/prime_theme.dart';
import '../../../widgets/novaryn_ui.dart';
import '../../../widgets/prime_ui.dart';

class EmiInfoScreen extends StatefulWidget {
  const EmiInfoScreen({super.key});

  @override
  State<EmiInfoScreen> createState() => _EmiInfoScreenState();
}

class _EmiInfoScreenState extends State<EmiInfoScreen> with TickerProviderStateMixin {
  DeviceInfoResponse? deviceInfo;
  bool isLoading = true;
  String? errorMessage;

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

    _fetchDeviceInfo();
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    _slideCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchDeviceInfo() async {
    setState(() {
      isLoading = true;
      errorMessage = null;
    });
    
    try {
      NetworkHelper.logNetworkStatus('fetchDeviceInfoWithDeviceImei');
      final hasNetwork = await NetworkHelper.isNetworkAvailable();
      
      if (!hasNetwork) {
        setState(() {
          isLoading = false;
          errorMessage = 'No internet connection. Please check your network and try again.';
        });
        print('⚠️ No network - skipping EMI info fetch');
        return;
      }
      
      final info = await PolicyApiService.fetchDeviceInfoWithDeviceImei(
        imei1: await _getSavedImei1(),
        imei2: await _getSavedImei2(),
      );
      setState(() {
        deviceInfo = info;
        isLoading = false;
        if (info == null) {
          errorMessage = 'Unable to fetch device information. Please try again later.';
        }
      });
    } catch (e) {
      setState(() {
        isLoading = false;
        errorMessage = 'Network error: Unable to load device information. Please check your connection and try again.';
      });
      print('❌ EMI info fetch error: $e');
    }
  }
  
  Future<String?> _getSavedImei1() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return cleanOrRaw(prefs.getString('user_imei1'));
    } catch (e) {
      print('Error getting saved IMEI1: $e');
      return null;
    }
  }
  
  Future<String?> _getSavedImei2() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return cleanOrRaw(prefs.getString('user_imei2'));
    } catch (e) {
      print('Error getting saved IMEI2: $e');
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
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
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: Text(
          '${AppConfig.paymentTerm} Information',
          style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
        ),
        backgroundColor: const Color(0xFF2E3192),
        elevation: 0,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: _fetchDeviceInfo,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _fetchDeviceInfo,
        child: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    if (isLoading) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(color: Color(0xFF2E3192)),
            const SizedBox(height: 16),
            Text(
              'Loading ${AppConfig.paymentTerm} Information...',
              style: const TextStyle(fontSize: 16, color: Colors.grey),
            ),
          ],
        ),
      );
    }

    if (errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.error_outline, size: 64, color: Colors.red[400]),
              const SizedBox(height: 16),
              Text(
                'Error',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Colors.red[400],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                errorMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16, color: Colors.grey),
              ),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: _fetchDeviceInfo,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2E3192),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (deviceInfo == null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.phone_android, size: 64, color: Colors.grey[400]),
            const SizedBox(height: 16),
            Text(
              'No Device Information',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.grey[600],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Unable to retrieve ${AppConfig.paymentTerm} details',
              style: const TextStyle(fontSize: 16, color: Colors.grey),
            ),
          ],
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildCustomerInfoCard(),
          const SizedBox(height: 16),
          _buildDeviceInfoCard(),
          const SizedBox(height: 16),
          _buildEmiSummaryCard(),
          const SizedBox(height: 16),
          _buildEmiListCard(),
        ],
      ),
    );
  }

  Widget _buildCustomerInfoCard() {
    final customer = deviceInfo!.customer;
    final user = deviceInfo!.user;

    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2E3192).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.person,
                    color: Color(0xFF2E3192),
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                const Text(
                  'Customer Information',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF2E3192),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildInfoRow('Customer Name', customer.customerName),
            _buildInfoRow('Phone Number', customer.phoneNumber),
            _buildInfoRow('Address', user.address),
            _buildInfoRow('User Name', user.userName),
            _buildInfoRow('User Phone', user.phone),
          ],
        ),
      ),
    );
  }

  Widget _buildDeviceInfoCard() {
    final customer = deviceInfo!.customer;

    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2E3192).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.phone_android,
                    color: Color(0xFF2E3192),
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                const Text(
                  'Device Information',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF2E3192),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildInfoRow('Brand', customer.brand),
            _buildInfoRow('Model', customer.model),
            _buildInfoRow('IMEI 1', customer.imei1),
            if (customer.imei2.isNotEmpty) _buildInfoRow('IMEI 2', customer.imei2),
            _buildInfoRow('Device Price', '${AppConfig.currencySymbol}${(double.tryParse(customer.devicePrice) ?? 0.0).toStringAsFixed(2)}'),
            _buildInfoRow('Processing Fee', '${AppConfig.currencySymbol}${(double.tryParse(customer.processingFee) ?? 0.0).toStringAsFixed(2)}'),
            _buildInfoRow('Down Payment', '${AppConfig.currencySymbol}${(double.tryParse(customer.downPayment) ?? 0.0).toStringAsFixed(2)}'),
            _buildInfoRow('Monthly ${AppConfig.paymentTerm}', '${AppConfig.currencySymbol}${(double.tryParse(customer.monthlyEmi) ?? 0.0).toStringAsFixed(2)}'),
            _buildInfoRow('Interest Rate', '${customer.interestRate}%'),
            _buildInfoRow('Number of ${AppConfig.paymentTerm}s', customer.numberOfEmi),
          ],
        ),
      ),
    );
  }

  Widget _buildEmiSummaryCard() {
    final summary = deviceInfo!.emiSummary;

    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2E3192).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.account_balance_wallet,
                    color: Color(0xFF2E3192),
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  '${AppConfig.paymentTerm} Summary',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF2E3192),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _buildSummaryItem(
                    'Total ${AppConfig.paymentTerm}',
                    '${(summary.totalEmi)}',
                    Colors.blue,
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _buildSummaryItem(
                    'Paid ${AppConfig.paymentTerm}',
                    '${summary.paidEmi ?? 0}',
                    Colors.green,
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _buildSummaryItem(
                    'Pending ${AppConfig.paymentTerm}',
                    '${summary.pendingEmi ?? 0}',
                    Colors.orange,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF2E3192).withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Total Amount',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF2E3192),
                    ),
                  ),
                  Text(
                    '${AppConfig.currencySymbol}${summary.totalAmount.toStringAsFixed(2)}',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF2E3192),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryItem(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: color.withOpacity(0.8),
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmiListCard() {
    final emiList = deviceInfo!.emiList;

    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2E3192).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.list_alt,
                    color: Color(0xFF2E3192),
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  '${AppConfig.paymentTerm} Schedule',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF2E3192),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: emiList.length,
              separatorBuilder: (context, index) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final emi = emiList[index];
                return _buildEmiTile(emi);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmiTile(EmiDetail emi) {
    Color statusColor;
    String statusText;
    IconData statusIcon;
    bool hasPenalty = false;
    double penaltyAmount = 0.0;

    if (emi.isPaid) {
      statusColor = Colors.green;
      statusText = 'Paid';
      statusIcon = Icons.check_circle;
    } else if (emi.isOverdue()) {
      statusColor = Colors.red;
      statusText = 'Overdue';
      statusIcon = Icons.warning;
      if (deviceInfo != null && deviceInfo!.penalty > 0) {
        hasPenalty = true;
        penaltyAmount = deviceInfo!.penalty;
      }
    } else {
      statusColor = Colors.orange;
      statusText = 'Pending';
      statusIcon = Icons.schedule;
    }

    final double baseAmount = double.tryParse(emi.amount) ?? 0.0;
    final double totalEmiAmount = baseAmount + penaltyAmount;

    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        backgroundColor: statusColor.withOpacity(0.1),
        child: Text(
          '${emi.emiNo}',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: statusColor,
          ),
        ),
      ),
      title: Text(
        '${AppConfig.paymentTerm} ${emi.emiNo}',
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Due: ${_formatDate(emi.dueDate)}',
            style: TextStyle(color: Colors.grey[600]),
          ),
          if (hasPenalty)
            Container(
              margin: const EdgeInsets.only(top: 4),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.red[50],
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: Colors.red[100]!),
              ),
              child: Text(
                'Penalty: ${AppConfig.currencySymbol}${penaltyAmount.toStringAsFixed(2)} included',
                style: TextStyle(
                  color: Colors.red[700],
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
        ],
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '${AppConfig.currencySymbol}${totalEmiAmount.toStringAsFixed(2)}',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: hasPenalty ? Colors.red[700] : Colors.black,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    statusIcon,
                    size: 16,
                    color: statusColor,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    statusText,
                    style: TextStyle(
                      color: statusColor,
                      fontWeight: FontWeight.w500,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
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
            width: 120,
            child: Text(
              '$label:',
              style: TextStyle(
                fontWeight: FontWeight.w500,
                color: Colors.grey[600],
                fontSize: 14,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value.isEmpty ? 'N/A' : value,
              style: const TextStyle(
                fontWeight: FontWeight.w500,
                fontSize: 14,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatDate(String dateString) {
    try {
      final date = DateTime.parse(dateString);
      return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
    } catch (e) {
      return dateString;
    }
  }

  // ==================== Novaryn flavor UI ====================
  // Distinct layout vs FastEmi: brand/back hero with the outstanding total,
  // summary as three tinted pill-stats, white detail cards, and a schedule of
  // NvCard tiles. Same data model, refresh and date formatting.
  // ── Prime Locker flavor UI (dark navy + gold) ──────────────────────────────
  Widget _buildPrimeUI(BuildContext context) {
    return Scaffold(
      backgroundColor: PL.bg0,
      body: PlBackground(
        child: RefreshIndicator(
          color: PL.gold,
          backgroundColor: PL.card,
          onRefresh: _fetchDeviceInfo,
          child: FadeTransition(
            opacity: _fadeAnim,
            child: SlideTransition(
              position: _slideAnim,
              child: _buildPrimeBody(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _plHero({required Widget below}) {
    final topInset = MediaQuery.of(context).viewPadding.top;
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: PL.headerGradient,
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(28),
          bottomRight: Radius.circular(28),
        ),
        border: Border(bottom: BorderSide(color: PL.goldBorder, width: 1.2)),
      ),
      padding: EdgeInsets.fromLTRB(12, topInset + 10, 20, 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PlGlassIconButton(
                icon: Icons.arrow_back_rounded,
                size: 40,
                onTap: () => Navigator.of(context).pop(),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text('${AppConfig.paymentTerm} Details',
                    style: PL.font(
                        size: 20,
                        weight: FontWeight.w800,
                        color: PL.textWhite)),
              ),
              PlGlassIconButton(
                icon: Icons.refresh_rounded,
                size: 40,
                onTap: _fetchDeviceInfo,
              ),
            ],
          ),
          below,
        ],
      ),
    );
  }

  Widget _buildPrimeBody() {
    if (isLoading) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(color: PL.gold),
            const SizedBox(height: 16),
            Text('Loading ${AppConfig.paymentTerm} information...',
                style: PL.font(size: 14, color: PL.textMuted)),
          ],
        ),
      );
    }

    if (errorMessage != null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          _plHero(below: const SizedBox.shrink()),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
            child: Column(
              children: [
                const PlGoldIcon(
                    icon: Icons.wifi_off_rounded, size: 60, radius: 18),
                const SizedBox(height: 18),
                Text('Sync Error',
                    style: PL.font(
                        size: 19, weight: FontWeight.w800, color: PL.red)),
                const SizedBox(height: 8),
                Text(errorMessage!,
                    textAlign: TextAlign.center,
                    style: PL.font(size: 13.5, color: PL.textMuted, height: 1.4)),
                const SizedBox(height: 22),
                PlGoldButton(
                  label: 'Retry Connection',
                  icon: Icons.refresh_rounded,
                  onPressed: _fetchDeviceInfo,
                ),
              ],
            ),
          ),
        ],
      );
    }

    if (deviceInfo == null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          _plHero(below: const SizedBox.shrink()),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
            child: Column(
              children: [
                const PlGoldIcon(
                    icon: Icons.phonelink_erase_rounded, size: 60, radius: 18),
                const SizedBox(height: 18),
                Text('No ${AppConfig.paymentTerm} information',
                    style: PL.font(
                        size: 18, weight: FontWeight.w700, color: PL.textMuted)),
                const SizedBox(height: 8),
                Text('Pull down to refresh and try again.',
                    textAlign: TextAlign.center,
                    style: PL.font(size: 13.5, color: PL.textDim)),
              ],
            ),
          ),
        ],
      );
    }

    final c = deviceInfo!.customer;
    final u = deviceInfo!.user;
    final summary = deviceInfo!.emiSummary;
    final cur = AppConfig.currencySymbol;

    String money(String? v) =>
        '$cur${(double.tryParse(v ?? '0') ?? 0.0).toStringAsFixed(2)}';

    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          child: _plHero(
            below: Padding(
              padding: const EdgeInsets.only(left: 4, top: 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('OUTSTANDING AMOUNT',
                      style: PL.font(
                          size: 11,
                          weight: FontWeight.w700,
                          color: PL.textGold,
                          letterSpacing: 1.5)),
                  const SizedBox(height: 6),
                  Text('$cur${summary.totalAmount.toStringAsFixed(2)}',
                      style: PL.font(
                          size: 34,
                          weight: FontWeight.w800,
                          color: PL.textWhite)),
                ],
              ),
            ),
          ),
        ),

        // Summary stats
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          sliver: SliverToBoxAdapter(
            child: Row(
              children: [
                Expanded(
                    child: _plStat('Total', '${summary.totalEmi}', PL.gold)),
                const SizedBox(width: 12),
                Expanded(
                    child: _plStat('Paid', '${summary.paidEmi}', PL.green)),
                const SizedBox(width: 12),
                Expanded(
                    child: _plStat(
                        'Pending', '${summary.pendingEmi}', PL.amber)),
              ],
            ),
          ),
        ),

        // Detail cards
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              children: [
                const Align(
                    alignment: Alignment.centerLeft,
                    child: PlSectionTitle('Customer')),
                PlCard(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 8),
                  child: Column(
                    children: [
                      PlInfoRow(
                          icon: Icons.person_rounded,
                          label: 'Customer Name',
                          value: c.customerName),
                      PlInfoRow(
                          icon: Icons.phone_rounded,
                          label: 'Phone Number',
                          value: c.phoneNumber),
                      PlInfoRow(
                          icon: Icons.location_on_rounded,
                          label: 'Address',
                          value: u.address),
                      PlInfoRow(
                          icon: Icons.store_rounded,
                          label: 'Retailer Name',
                          value: u.userName),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                const Align(
                    alignment: Alignment.centerLeft,
                    child: PlSectionTitle('Device & Plan')),
                PlCard(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 8),
                  child: Column(
                    children: [
                      PlInfoRow(
                          icon: Icons.branding_watermark_rounded,
                          label: 'Brand',
                          value: c.brand),
                      PlInfoRow(
                          icon: Icons.phone_android_rounded,
                          label: 'Model',
                          value: c.model),
                      PlInfoRow(
                          icon: Icons.fingerprint_rounded,
                          label: 'IMEI 1',
                          value: c.imei1),
                      if (c.imei2.isNotEmpty)
                        PlInfoRow(
                            icon: Icons.fingerprint_rounded,
                            label: 'IMEI 2',
                            value: c.imei2),
                      PlInfoRow(
                          icon: Icons.sell_rounded,
                          label: 'Device Price',
                          value: money(c.devicePrice)),
                      PlInfoRow(
                          icon: Icons.payments_rounded,
                          label: 'Down Payment',
                          value: money(c.downPayment)),
                      PlInfoRow(
                          icon: Icons.calendar_month_rounded,
                          label: 'Monthly ${AppConfig.paymentTerm}',
                          value: money(c.monthlyEmi)),
                      PlInfoRow(
                          icon: Icons.percent_rounded,
                          label: 'Interest Rate',
                          value: '${c.interestRate}%'),
                      PlInfoRow(
                          icon: Icons.format_list_numbered_rounded,
                          label: 'Number of ${AppConfig.paymentTerm}s',
                          value: c.numberOfEmi),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),

        // Schedule
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 8),
            child: Align(
                alignment: Alignment.centerLeft,
                child: PlSectionTitle('${AppConfig.paymentTerm} Schedule')),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, index) => _buildPlEmiTile(deviceInfo!.emiList[index]),
              childCount: deviceInfo!.emiList.length,
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 32)),
      ],
    );
  }

  Widget _plStat(String label, String value, Color color) {
    return Container(
      decoration: PL.cardDecoration(
          border: color.withValues(alpha: 0.45), borderWidth: 1.2),
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      child: Column(
        children: [
          Text(label.toUpperCase(),
              style: PL.font(
                  size: 10,
                  weight: FontWeight.w700,
                  color: PL.textMuted,
                  letterSpacing: 0.6)),
          const SizedBox(height: 6),
          Text(value,
              style: PL.font(size: 20, weight: FontWeight.w800, color: color)),
        ],
      ),
    );
  }

  Widget _buildPlEmiTile(EmiDetail emi) {
    Color statusColor;
    String statusText;
    IconData statusIcon;
    bool hasPenalty = false;
    double penaltyAmount = 0.0;

    if (emi.isPaid) {
      statusColor = PL.green;
      statusText = 'Paid';
      statusIcon = Icons.check_circle_rounded;
    } else if (emi.isOverdue()) {
      statusColor = PL.red;
      statusText = 'Overdue';
      statusIcon = Icons.error_rounded;
      if (deviceInfo != null && deviceInfo!.penalty > 0) {
        hasPenalty = true;
        penaltyAmount = deviceInfo!.penalty;
      }
    } else {
      statusColor = PL.amber;
      statusText = 'Pending';
      statusIcon = Icons.schedule_rounded;
    }

    final double baseAmount = double.tryParse(emi.amount) ?? 0.0;
    final double totalEmiAmount = baseAmount + penaltyAmount;
    final cur = AppConfig.currencySymbol;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: PL.cardDecoration(
          border: statusColor.withValues(alpha: 0.4), borderWidth: 1.2),
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text('${emi.emiNo}',
                style: PL.font(
                    size: 15, weight: FontWeight.w700, color: statusColor)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${AppConfig.paymentTerm} ${emi.emiNo}',
                    style: PL.font(
                        size: 14.5,
                        weight: FontWeight.w700,
                        color: PL.textWhite)),
                const SizedBox(height: 2),
                Text('Due ${_formatDate(emi.dueDate)}',
                    style: PL.font(size: 12, color: PL.textMuted)),
                if (hasPenalty) ...[
                  const SizedBox(height: 6),
                  PlPill(
                      label: 'Penalty $cur${penaltyAmount.toStringAsFixed(2)}',
                      color: PL.red),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('$cur${totalEmiAmount.toStringAsFixed(2)}',
                  style: PL.font(
                      size: 15,
                      weight: FontWeight.w700,
                      color: hasPenalty ? PL.red : PL.textWhite)),
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(statusIcon, size: 13, color: statusColor),
                  const SizedBox(width: 4),
                  Text(statusText,
                      style: PL.font(
                          size: 11,
                          weight: FontWeight.w600,
                          color: statusColor)),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildNovarynUI(BuildContext context) {
    return Scaffold(
      backgroundColor: NV.pageBg,
      body: NvPageBackground(
        child: RefreshIndicator(
          color: NV.blue,
          onRefresh: _fetchDeviceInfo,
          child: FadeTransition(
            opacity: _fadeAnim,
            child: SlideTransition(
              position: _slideAnim,
              child: _buildNovarynBody(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _nvHero({required Widget below}) {
    return NvHeroBackground(
      borderRadius: const BorderRadius.only(
        bottomLeft: Radius.circular(30),
        bottomRight: Radius.circular(30),
      ),
      child: SafeArea(
        top: false,
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 20, 26),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  NvGlassIconButton(
                    icon: Icons.arrow_back_rounded,
                    size: 40,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text('${AppConfig.paymentTerm} Details',
                        style: NV.font(
                            size: 20,
                            weight: FontWeight.w700,
                            color: Colors.white)),
                  ),
                  NvGlassIconButton(
                    icon: Icons.refresh_rounded,
                    size: 40,
                    onTap: _fetchDeviceInfo,
                  ),
                ],
              ),
              below,
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNovarynBody() {
    if (isLoading) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(color: NV.blue),
            const SizedBox(height: 16),
            Text('Loading ${AppConfig.paymentTerm} information...',
                style: NV.font(size: 14, color: NV.textMid)),
          ],
        ),
      );
    }

    if (errorMessage != null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          _nvHero(below: const SizedBox.shrink()),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
            child: Column(
              children: [
                const NvGlossyIcon(
                    icon: Icons.wifi_off_rounded, color: NV.red, size: 60),
                const SizedBox(height: 18),
                Text('Sync Error',
                    style: NV.font(
                        size: 19, weight: FontWeight.w700, color: NV.red)),
                const SizedBox(height: 8),
                Text(errorMessage!,
                    textAlign: TextAlign.center,
                    style: NV.font(size: 13.5, color: NV.textMid, height: 1.4)),
                const SizedBox(height: 22),
                NvGradientButton(
                  label: 'Retry Connection',
                  icon: Icons.refresh_rounded,
                  onPressed: _fetchDeviceInfo,
                ),
              ],
            ),
          ),
        ],
      );
    }

    if (deviceInfo == null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          _nvHero(below: const SizedBox.shrink()),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
            child: Column(
              children: [
                const NvGlossyIcon(
                    icon: Icons.phonelink_erase_rounded,
                    color: NV.textLight,
                    size: 60),
                const SizedBox(height: 18),
                Text('No ${AppConfig.paymentTerm} information',
                    style: NV.font(
                        size: 18, weight: FontWeight.w700, color: NV.textMid)),
                const SizedBox(height: 8),
                Text('Pull down to refresh and try again.',
                    textAlign: TextAlign.center,
                    style: NV.font(size: 13.5, color: NV.textLight)),
              ],
            ),
          ),
        ],
      );
    }

    final c = deviceInfo!.customer;
    final u = deviceInfo!.user;
    final summary = deviceInfo!.emiSummary;
    final cur = AppConfig.currencySymbol;

    String money(String? v) =>
        '$cur${(double.tryParse(v ?? '0') ?? 0.0).toStringAsFixed(2)}';

    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          child: _nvHero(
            below: Padding(
              padding: const EdgeInsets.only(left: 4, top: 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('OUTSTANDING AMOUNT',
                      style: NV.font(
                          size: 11,
                          weight: FontWeight.w700,
                          color: Colors.white.withValues(alpha: 0.75),
                          letterSpacing: 1.5)),
                  const SizedBox(height: 6),
                  Text('$cur${summary.totalAmount.toStringAsFixed(2)}',
                      style: NV.font(
                          size: 34,
                          weight: FontWeight.w700,
                          color: Colors.white)),
                ],
              ),
            ),
          ),
        ),

        // Summary stat pills
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          sliver: SliverToBoxAdapter(
            child: Row(
              children: [
                Expanded(
                    child: _nvStat('Total', '${summary.totalEmi}', NV.blue)),
                const SizedBox(width: 12),
                Expanded(
                    child: _nvStat(
                        'Paid', '${summary.paidEmi ?? 0}', NV.green)),
                const SizedBox(width: 12),
                Expanded(
                    child: _nvStat(
                        'Pending', '${summary.pendingEmi ?? 0}', NV.amber)),
              ],
            ),
          ),
        ),

        // Detail cards
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              children: [
                const Align(
                    alignment: Alignment.centerLeft,
                    child: NvSectionLabel('Customer')),
                NvCard(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    children: [
                      NvInfoLine('Customer Name', c.customerName),
                      if (AppConfig.showsLoanCardNo && c.loanCardNo.isNotEmpty)
                        NvInfoLine('Loan Card No', c.loanCardNo),
                      NvInfoLine('Phone Number', c.phoneNumber),
                      NvInfoLine('Address', u.address),
                      NvInfoLine('Retailer Name', u.userName, last: true),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                const Align(
                    alignment: Alignment.centerLeft,
                    child: NvSectionLabel('Device & Plan')),
                NvCard(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    children: [
                      NvInfoLine('Brand', c.brand),
                      NvInfoLine('Model', c.model),
                      NvInfoLine('IMEI 1', c.imei1),
                      if (c.imei2.isNotEmpty) NvInfoLine('IMEI 2', c.imei2),
                      NvInfoLine('Device Price', money(c.devicePrice)),
                      NvInfoLine('Down Payment', money(c.downPayment)),
                      NvInfoLine(
                          'Monthly ${AppConfig.paymentTerm}', money(c.monthlyEmi)),
                      NvInfoLine('Interest Rate', '${c.interestRate}%'),
                      NvInfoLine('Number of ${AppConfig.paymentTerm}s',
                          c.numberOfEmi,
                          last: true),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),

        // Schedule
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 8),
            child: Align(
                alignment: Alignment.centerLeft,
                child: NvSectionLabel('${AppConfig.paymentTerm} Schedule')),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, index) => _buildNvEmiTile(deviceInfo!.emiList[index]),
              childCount: deviceInfo!.emiList.length,
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 32)),
      ],
    );
  }

  Widget _nvStat(String label, String value, Color color) {
    return NvCard(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      borderColor: color.withValues(alpha: 0.2),
      child: Column(
        children: [
          Text(label.toUpperCase(),
              style: NV.font(
                  size: 10, weight: FontWeight.w700, color: NV.textLight,
                  letterSpacing: 0.6)),
          const SizedBox(height: 6),
          Text(value,
              style: NV.font(size: 20, weight: FontWeight.w700, color: color)),
        ],
      ),
    );
  }

  Widget _buildNvEmiTile(EmiDetail emi) {
    Color statusColor;
    String statusText;
    IconData statusIcon;
    bool hasPenalty = false;
    double penaltyAmount = 0.0;

    if (emi.isPaid) {
      statusColor = NV.green;
      statusText = 'Paid';
      statusIcon = Icons.check_circle_rounded;
    } else if (emi.isOverdue()) {
      statusColor = NV.red;
      statusText = 'Overdue';
      statusIcon = Icons.error_rounded;
      if (deviceInfo != null && deviceInfo!.penalty > 0) {
        hasPenalty = true;
        penaltyAmount = deviceInfo!.penalty;
      }
    } else {
      statusColor = NV.amber;
      statusText = 'Pending';
      statusIcon = Icons.schedule_rounded;
    }

    final double baseAmount = double.tryParse(emi.amount) ?? 0.0;
    final double totalEmiAmount = baseAmount + penaltyAmount;
    final cur = AppConfig.currencySymbol;

    return NvCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      borderColor: statusColor.withValues(alpha: 0.2),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text('${emi.emiNo}',
                style: NV.font(
                    size: 15, weight: FontWeight.w700, color: statusColor)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${AppConfig.paymentTerm} ${emi.emiNo}',
                    style: NV.font(size: 14.5, weight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text('Due ${_formatDate(emi.dueDate)}',
                    style: NV.font(size: 12, color: NV.textMid)),
                if (hasPenalty) ...[
                  const SizedBox(height: 6),
                  NvPill(
                      label:
                          'Penalty $cur${penaltyAmount.toStringAsFixed(2)}',
                      color: NV.red),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('$cur${totalEmiAmount.toStringAsFixed(2)}',
                  style: NV.font(
                      size: 15,
                      weight: FontWeight.w700,
                      color: hasPenalty ? NV.red : NV.textDark)),
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(statusIcon, size: 13, color: statusColor),
                  const SizedBox(width: 4),
                  Text(statusText,
                      style: NV.font(
                          size: 11,
                          weight: FontWeight.w600,
                          color: statusColor)),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ==================== FastEMI Custom UI ====================
  Widget _buildFastEmiUI(BuildContext context) {
    return Scaffold(
      backgroundColor: FastEmiTheme.surfaceGrey,
      body: RefreshIndicator(
        color: FastEmiTheme.lime,
        backgroundColor: FastEmiTheme.bgDark,
        onRefresh: _fetchDeviceInfo,
        child: FadeTransition(
          opacity: _fadeAnim,
          child: SlideTransition(
            position: _slideAnim,
            child: _buildFastEmiBody(),
          ),
        ),
      ),
    );
  }

  Widget _buildFastEmiBody() {
    if (isLoading) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(color: FastEmiTheme.lime),
            const SizedBox(height: 16),
            Text(
              'Loading installment information...',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: FastEmiTheme.textMid,
              ),
            ),
          ],
        ),
      );
    }

    if (errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.error_outline_rounded, size: 64, color: Colors.red[400]),
              const SizedBox(height: 16),
              Text(
                'Sync Error',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: FastEmiTheme.red,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                errorMessage!,
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: FastEmiTheme.textMid,
                ),
              ),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: _fetchDeviceInfo,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Retry Connection'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: FastEmiTheme.bgDark,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (deviceInfo == null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.phone_android_rounded, size: 64, color: FastEmiTheme.textLight),
            const SizedBox(height: 16),
            Text(
              'No installment information',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: FastEmiTheme.textMid,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Unable to retrieve installment details.',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                color: FastEmiTheme.textLight,
              ),
            ),
          ],
        ),
      );
    }

    final summary = deviceInfo!.emiSummary;

    return CustomScrollView(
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
                padding: const EdgeInsets.fromLTRB(12, 16, 20, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Title row with Back & Refresh Buttons
                    Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Installment Details',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          icon: const Icon(Icons.refresh_rounded, color: Colors.white),
                          onPressed: _fetchDeviceInfo,
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    Padding(
                      padding: const EdgeInsets.only(left: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'PENDING INSTALLMENTS',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: Colors.white54,
                              letterSpacing: 1.8,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${AppConfig.currencySymbol}${summary.totalAmount.toStringAsFixed(2)}',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 36,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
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
        ),

        // 2. Section Label: Overview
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

        // 3. Stats Overview white cards row
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          sliver: SliverToBoxAdapter(
            child: Row(
              children: [
                Expanded(
                  child: _buildFastEmiSummaryItem(
                    'Total',
                    '${summary.totalEmi}',
                    FastEmiTheme.cobalt,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _buildFastEmiSummaryItem(
                    'Paid',
                    '${summary.paidEmi ?? 0}',
                    FastEmiTheme.green,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _buildFastEmiSummaryItem(
                    'Pending',
                    '${summary.pendingEmi ?? 0}',
                    FastEmiTheme.amber,
                  ),
                ),
              ],
            ),
          ),
        ),

        // 4. Customer & Device Details Cards
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              children: [
                _buildFastEmiDetailsCard(
                  title: "Customer Details",
                  icon: Icons.person_rounded,
                  accentColor: FastEmiTheme.cobalt,
                  rows: [
                    _buildDetailRow("Customer Name", deviceInfo!.customer.customerName),
                    _buildDetailRow("Phone Number", deviceInfo!.customer.phoneNumber),
                    _buildDetailRow("Address", deviceInfo!.user.address),
                    _buildDetailRow("Retailer Name", deviceInfo!.user.userName),
                  ],
                ),
                const SizedBox(height: 16),
                _buildFastEmiDetailsCard(
                  title: "Device Details",
                  icon: Icons.phone_android_rounded,
                  accentColor: FastEmiTheme.lime,
                  rows: [
                    _buildDetailRow("Brand", deviceInfo!.customer.brand),
                    _buildDetailRow("Model", deviceInfo!.customer.model),
                    _buildDetailRow("IMEI 1", deviceInfo!.customer.imei1),
                    _buildDetailRow("Down Payment", "${AppConfig.currencySymbol}${(double.tryParse(deviceInfo!.customer.downPayment) ?? 0.0).toStringAsFixed(2)}"),
                    _buildDetailRow("Monthly Charge", "${AppConfig.currencySymbol}${(double.tryParse(deviceInfo!.customer.monthlyEmi) ?? 0.0).toStringAsFixed(2)}"),
                  ],
                ),
              ],
            ),
          ),
        ),

        // 5. Section Label: Schedule
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 10),
            child: Text(
              'INSTALLMENT SCHEDULE',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: FastEmiTheme.textLight,
                letterSpacing: 1.8,
              ),
            ),
          ),
        ),

        // 6. Installments List
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                final emi = deviceInfo!.emiList[index];
                return _buildFastEmiTile(emi);
              },
              childCount: deviceInfo!.emiList.length,
            ),
          ),
        ),

        // Bottom spacer
        const SliverToBoxAdapter(
          child: SizedBox(height: 80),
        ),
      ],
    );
  }

  Widget _buildFastEmiSummaryItem(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        color: FastEmiTheme.cardBg,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: color.withOpacity(0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
        border: Border.all(color: color.withOpacity(0.12)),
      ),
      child: Column(
        children: [
          Text(
            label.toUpperCase(),
            style: GoogleFonts.plusJakartaSans(
              fontSize: 10,
              color: FastEmiTheme.textLight,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFastEmiDetailsCard({
    required String title,
    required IconData icon,
    required Color accentColor,
    required List<Widget> rows,
  }) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: FastEmiTheme.cardBg,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: FastEmiTheme.bgDark.withOpacity(0.04),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
        border: Border.all(color: FastEmiTheme.lime.withOpacity(0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: accentColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  icon,
                  color: accentColor,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                title,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: FastEmiTheme.textDark,
                ),
              ),
            ],
          ),
          const Divider(height: 24, thickness: 1, color: FastEmiTheme.surfaceGrey),
          ...rows,
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 4,
            child: Text(
              label,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: FastEmiTheme.textLight,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 6,
            child: Text(
              value.isEmpty ? 'N/A' : value,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: FastEmiTheme.textDark,
              ),
              textAlign: TextAlign.end,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFastEmiTile(EmiDetail emi) {
    Color statusColor;
    String statusText;
    IconData statusIcon;
    bool hasPenalty = false;
    double penaltyAmount = 0.0;

    if (emi.isPaid) {
      statusColor = FastEmiTheme.green;
      statusText = 'Paid';
      statusIcon = Icons.check_circle_rounded;
    } else if (emi.isOverdue()) {
      statusColor = FastEmiTheme.red;
      statusText = 'Overdue';
      statusIcon = Icons.error_rounded;
      if (deviceInfo != null && deviceInfo!.penalty > 0) {
        hasPenalty = true;
        penaltyAmount = deviceInfo!.penalty;
      }
    } else {
      statusColor = FastEmiTheme.amber;
      statusText = 'Pending';
      statusIcon = Icons.schedule_rounded;
    }

    final double baseAmount = double.tryParse(emi.amount) ?? 0.0;
    final double totalEmiAmount = baseAmount + penaltyAmount;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: FastEmiTheme.cardBg,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: FastEmiTheme.bgDark.withOpacity(0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
        border: Border.all(
          color: statusColor.withOpacity(0.12),
        ),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: CircleAvatar(
          backgroundColor: statusColor.withOpacity(0.1),
          child: Text(
            '${emi.emiNo}',
            style: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.w800,
              color: statusColor,
            ),
          ),
        ),
        title: Text(
          'Installment ${emi.emiNo}',
          style: GoogleFonts.plusJakartaSans(
            fontWeight: FontWeight.w800,
            color: FastEmiTheme.textDark,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Text(
              'Due: ${_formatDate(emi.dueDate)}',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: FastEmiTheme.textMid,
              ),
            ),
            if (hasPenalty)
              Container(
                margin: const EdgeInsets.only(top: 6),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.red[50],
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: Colors.red[100]!),
                ),
                child: Text(
                  'Penalty included: ${AppConfig.currencySymbol}${penaltyAmount.toStringAsFixed(2)}',
                  style: GoogleFonts.plusJakartaSans(
                    color: FastEmiTheme.red,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
          ],
        ),
        trailing: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '${AppConfig.currencySymbol}${totalEmiAmount.toStringAsFixed(2)}',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w900,
                fontSize: 15,
                color: hasPenalty ? FastEmiTheme.red : FastEmiTheme.textDark,
              ),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  statusIcon,
                  size: 14,
                  color: statusColor,
                ),
                const SizedBox(width: 4),
                Text(
                  statusText,
                  style: GoogleFonts.plusJakartaSans(
                    color: statusColor,
                    fontWeight: FontWeight.w700,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
