import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/hospital_data.dart';
import '../services/akesa_api.dart';
import '../theme/app_colors.dart';

class RegisteredHospitalsPage extends StatefulWidget {
  final dynamic authState;
  final List<HospitalData>? initialHospitals;

  const RegisteredHospitalsPage({
    super.key,
    required this.authState,
    this.initialHospitals,
  });

  @override
  State<RegisteredHospitalsPage> createState() =>
      _RegisteredHospitalsPageState();
}

class _RegisteredHospitalsPageState extends State<RegisteredHospitalsPage> {
  late final AkesaApi _api;
  final TextEditingController _searchController = TextEditingController();

  List<HospitalData> _hospitals = [];
  bool _loading = true;
  String? _errorMessage;
  String _selectedFilter = 'ALL'; // 'ALL', 'ACTIVE', 'INACTIVE'
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _api = AkesaApi(authState: widget.authState);

    if (widget.initialHospitals != null &&
        widget.initialHospitals!.isNotEmpty) {
      _hospitals = List.from(widget.initialHospitals!);
      _loading = false;
      // Tetap sinkronkan di background
      _fetchHospitals(silent: true);
    } else {
      _fetchHospitals();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _fetchHospitals({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _errorMessage = null;
      });
    }

    try {
      final result = await _api.getHospitals();
      if (!mounted) return;
      setState(() {
        _hospitals = result;
        _errorMessage = null;
      });
    } catch (e) {
      debugPrint('Error fetching registered hospitals: $e');
      if (!mounted) return;
      if (!silent) {
        setState(() {
          _errorMessage =
              'Gagal memuat daftar rumah sakit. Pastikan koneksi internet stabil.';
        });
      }
    } finally {
      if (mounted && !silent) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  List<HospitalData> get _filteredHospitals {
    final query = _searchQuery.trim().toLowerCase();

    return _hospitals.where((hospital) {
      // 1. Filter status / kriteria
      final status = hospital.status.toUpperCase();
      final isActive = status == 'ACTIVE' || status.isEmpty;
      if (_selectedFilter == 'ACTIVE' && !isActive) {
        return false;
      }
      if (_selectedFilter == 'INACTIVE' && isActive) {
        return false;
      }

      // 2. Filter search query
      if (query.isEmpty) return true;

      final matchName = hospital.name.toLowerCase().contains(query);
      final matchAddress = hospital.address.toLowerCase().contains(query);
      final matchPhone =
          hospital.phone?.toLowerCase().contains(query) ?? false;
      final matchEmail =
          hospital.email?.toLowerCase().contains(query) ?? false;
      final matchRegNum =
          hospital.registrationNumber?.toLowerCase().contains(query) ?? false;

      return matchName ||
          matchAddress ||
          matchPhone ||
          matchEmail ||
          matchRegNum;
    }).toList();
  }

  void _copyToClipboard(String text, String label) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$label berhasil disalin'),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredHospitals;
    final activeCount = _hospitals
        .where((h) => h.status.toUpperCase() == 'ACTIVE' || h.status.isEmpty)
        .length;

    return Scaffold(
      backgroundColor: const Color(0xFFF7FAF6),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: AppColors.textGreen,
            size: 20,
          ),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Rumah Sakit Terdaftar',
              style: TextStyle(
                color: AppColors.textGreen,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              'Jaringan Fasilitas Kesehatan Mitra Akesa',
              style: TextStyle(
                color: AppColors.secondaryText,
                fontSize: 11,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
      body: RefreshIndicator(
        color: AppColors.primaryGreen,
        onRefresh: () => _fetchHospitals(silent: false),
        child: _loading
            ? const Center(
                child: CircularProgressIndicator(
                  color: AppColors.primaryGreen,
                ),
              )
            : _errorMessage != null && _hospitals.isEmpty
                ? _buildErrorView()
                : CustomScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    slivers: [
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildHeaderBanner(activeCount),
                              const SizedBox(height: 16),
                              _buildSearchBar(),
                              const SizedBox(height: 12),
                              _buildFilterChips(),
                              const SizedBox(height: 16),
                              Row(
                                children: [
                                  Text(
                                    'Daftar Fasilitas Kesehatan (${filtered.length})',
                                    style: const TextStyle(
                                      color: AppColors.textGreen,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                            ],
                          ),
                        ),
                      ),
                      if (filtered.isEmpty)
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: _buildEmptySearchState(),
                        )
                      else
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                          sliver: SliverList(
                            delegate: SliverChildBuilderDelegate(
                              (context, index) {
                                final hospital = filtered[index];
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: _buildHospitalCard(hospital),
                                );
                              },
                              childCount: filtered.length,
                            ),
                          ),
                        ),
                    ],
                  ),
      ),
    );
  }

  // ==========================================================
  // WIDGETS
  // ==========================================================

  Widget _buildHeaderBanner(int activeCount) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF135334),
            Color(0xFF25734C),
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF135334).withValues(alpha: 0.18),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.local_hospital_rounded,
              color: Colors.white,
              size: 28,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Faskes Terintegrasi',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Pasien dapat berbagi rekam medis dengan mudah melalui QR di seluruh faskes ini.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: 11,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              children: [
                Text(
                  '${_hospitals.length}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Text(
                  'Total Faskes',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 9,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2EBE0)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x08000000),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: TextField(
        controller: _searchController,
        onChanged: (val) {
          setState(() {
            _searchQuery = val;
          });
        },
        style: const TextStyle(
          fontSize: 13,
          color: AppColors.textGreen,
        ),
        decoration: InputDecoration(
          hintText: 'Cari nama rumah sakit, kota, atau alamat...',
          hintStyle: const TextStyle(
            fontSize: 12,
            color: Color(0xFF9EAFA0),
          ),
          prefixIcon: const Icon(
            Icons.search_rounded,
            color: Color(0xFF7D9E7F),
            size: 20,
          ),
          suffixIcon: _searchQuery.isNotEmpty
              ? IconButton(
                  icon: const Icon(
                    Icons.close_rounded,
                    color: Color(0xFF8DA18A),
                    size: 18,
                  ),
                  onPressed: () {
                    _searchController.clear();
                    setState(() {
                      _searchQuery = '';
                    });
                  },
                )
              : null,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 12,
          ),
        ),
      ),
    );
  }

  Widget _buildFilterChips() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _buildChipItem('Semua', 'ALL'),
          const SizedBox(width: 8),
          _buildChipItem('Aktif Melayani', 'ACTIVE'),
          const SizedBox(width: 8),
          _buildChipItem('Tidak Aktif', 'INACTIVE'),
        ],
      ),
    );
  }

  Widget _buildChipItem(String label, String value) {
    final isSelected = _selectedFilter == value;
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () {
        setState(() {
          _selectedFilter = value;
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.darkGreen : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected
                ? AppColors.darkGreen
                : const Color(0xFFD6E2D4),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : AppColors.textGreen,
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _buildHospitalCard(HospitalData hospital) {
    final status = hospital.status.toUpperCase();
    final isActive = status == 'ACTIVE' || status.isEmpty;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE4EDE1)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x06000000),
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _showHospitalDetailSheet(hospital),
          child: Padding(
            padding: const EdgeInsets.all(15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: AppColors.lightGreen,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.apartment_rounded,
                        color: AppColors.primaryGreen,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            hospital.name,
                            style: const TextStyle(
                              color: AppColors.textGreen,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: isActive
                                  ? const Color(0xFFE8F6ED)
                                  : const Color(0xFFF1F2F0),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: isActive
                                        ? const Color(0xFF12824C)
                                        : const Color(0xFF858C84),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  isActive ? 'Aktif Melayani' : 'Nonaktif',
                                  style: TextStyle(
                                    color: isActive
                                        ? const Color(0xFF12824C)
                                        : const Color(0xFF858C84),
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: Color(0xFFB0BFB0),
                      size: 22,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Divider(height: 1, color: Color(0xFFF0F4EF)),
                const SizedBox(height: 10),
                if (hospital.address.isNotEmpty) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.location_on_outlined,
                        color: Color(0xFF758F73),
                        size: 15,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          hospital.address,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF5E6B5D),
                            fontSize: 12,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                ],
                Row(
                  children: [
                    if (hospital.phone != null &&
                        hospital.phone!.trim().isNotEmpty) ...[
                      const Icon(
                        Icons.phone_outlined,
                        color: Color(0xFF758F73),
                        size: 14,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        hospital.phone!,
                        style: const TextStyle(
                          color: Color(0xFF5E6B5D),
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(width: 14),
                    ],
                    if (hospital.email != null &&
                        hospital.email!.trim().isNotEmpty) ...[
                      const Icon(
                        Icons.email_outlined,
                        color: Color(0xFF758F73),
                        size: 14,
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          hospital.email!,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF5E6B5D),
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF3F8F2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.verified_user_outlined,
                        color: AppColors.primaryGreen,
                        size: 13,
                      ),
                      SizedBox(width: 6),
                      Text(
                        'Mendukung QR Akesa & Riwayat Digital',
                        style: TextStyle(
                          color: AppColors.darkGreen,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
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
    );
  }

  void _showHospitalDetailSheet(HospitalData hospital) {
    final status = hospital.status.toUpperCase();
    final isActive = status == 'ACTIVE' || status.isEmpty;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFD4E0D2),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      color: AppColors.lightGreen,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.local_hospital_rounded,
                      color: AppColors.primaryGreen,
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          hospital.name,
                          style: const TextStyle(
                            color: AppColors.textGreen,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: isActive
                                    ? const Color(0xFF12824C)
                                    : const Color(0xFF858C84),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              isActive
                                  ? 'Faskes Aktif Terdaftar'
                                  : 'Status Nonaktif',
                              style: TextStyle(
                                color: isActive
                                    ? const Color(0xFF12824C)
                                    : const Color(0xFF858C84),
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Divider(color: Color(0xFFE8EFE6)),
              const SizedBox(height: 10),

              // Alamat
              if (hospital.address.isNotEmpty) ...[
                _buildDetailSectionTitle('Alamat Lengkap'),
                const SizedBox(height: 4),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        hospital.address,
                        style: const TextStyle(
                          color: Color(0xFF435242),
                          fontSize: 13,
                          height: 1.4,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.copy_rounded,
                        color: AppColors.primaryGreen,
                        size: 18,
                      ),
                      tooltip: 'Salin Alamat',
                      onPressed: () =>
                          _copyToClipboard(hospital.address, 'Alamat'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ],

              // Kontak
              if ((hospital.phone != null && hospital.phone!.isNotEmpty) ||
                  (hospital.email != null && hospital.email!.isNotEmpty)) ...[
                _buildDetailSectionTitle('Kontak Informasi'),
                const SizedBox(height: 6),
                if (hospital.phone != null && hospital.phone!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.phone_rounded,
                          color: AppColors.primaryGreen,
                          size: 16,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            hospital.phone!,
                            style: const TextStyle(
                              color: Color(0xFF435242),
                              fontSize: 13,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.copy_rounded,
                            color: AppColors.primaryGreen,
                            size: 18,
                          ),
                          tooltip: 'Salin Telepon',
                          onPressed: () =>
                              _copyToClipboard(hospital.phone!, 'Nomor telepon'),
                        ),
                      ],
                    ),
                  ),
                if (hospital.email != null && hospital.email!.isNotEmpty)
                  Row(
                    children: [
                      const Icon(
                        Icons.email_rounded,
                        color: AppColors.primaryGreen,
                        size: 16,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          hospital.email!,
                          style: const TextStyle(
                            color: Color(0xFF435242),
                            fontSize: 13,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.copy_rounded,
                          color: AppColors.primaryGreen,
                          size: 18,
                        ),
                        tooltip: 'Salin Email',
                        onPressed: () =>
                            _copyToClipboard(hospital.email!, 'Email'),
                      ),
                    ],
                  ),
                const SizedBox(height: 12),
              ],

              // Panduan Berobat
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF3F8F2),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFDEEBDC)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(
                          Icons.info_outline_rounded,
                          color: AppColors.darkGreen,
                          size: 16,
                        ),
                        SizedBox(width: 6),
                        Text(
                          'Cara Berobat di Faskes Ini',
                          style: TextStyle(
                            color: AppColors.darkGreen,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '1. Datang ke loket pendaftaran rumah sakit ini.\n'
                      '2. Buka tab Beranda Akesa dan tunjukkan QR Pasien Anda.\n'
                      '3. Faskes akan meminta persetujuan akses rekam medis. Tekan tombol Setujui pada permintaan yang masuk.',
                      style: TextStyle(
                        color: const Color(0xFF435242).withValues(alpha: 0.9),
                        fontSize: 11,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.darkGreen,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text(
                    'Tutup',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDetailSectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        color: AppColors.secondaryText,
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.2,
      ),
    );
  }

  Widget _buildEmptySearchState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 70,
              height: 70,
              decoration: const BoxDecoration(
                color: Color(0xFFEAF2E9),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.search_off_rounded,
                color: Color(0xFF759174),
                size: 34,
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Faskes Tidak Ditemukan',
              style: TextStyle(
                color: AppColors.textGreen,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Tidak ada fasilitas kesehatan yang cocok dengan kata kunci atau filter yang Anda pilih.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.secondaryText,
                fontSize: 12,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: () {
                _searchController.clear();
                setState(() {
                  _searchQuery = '';
                  _selectedFilter = 'ALL';
                });
              },
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: Color(0xFFB5CBB2)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: const Text(
                'Reset Pencarian',
                style: TextStyle(
                  color: AppColors.darkGreen,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              color: AppColors.errorText,
              size: 44,
            ),
            const SizedBox(height: 12),
            Text(
              _errorMessage ?? 'Terjadi kesalahan',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textGreen,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primaryGreen,
              ),
              onPressed: () => _fetchHospitals(),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Coba Lagi'),
            ),
          ],
        ),
      ),
    );
  }
}
