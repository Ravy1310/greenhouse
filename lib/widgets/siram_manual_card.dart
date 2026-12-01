import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/mqtt_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';

class SiramManualCard extends StatelessWidget {
  const SiramManualCard({super.key});

  String _fmt(int detik) {
    final m = detik ~/ 60;
    final d = (detik % 60).toString().padLeft(2, '0');
    return '$m:$d';
  }

  String _subtitle(MqttLink link, bool online, PerangkatStatus s) {
    if (link != MqttLink.terhubung) return 'Katup 1 · Belum terhubung ke broker';
    if (!online) return 'Katup 1 · Perangkat offline';
    if (s.pompa) {
      return 'Katup 1 · Menyiram (${s.sumber})';
    }
    if (s.alarmFlow) return 'Katup 1 · Pompa dimatikan: tidak ada aliran';
    return 'Katup 1 · Siap digunakan';
  }

  Widget _stat(IconData icon, String label, String value) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, size: 18, color: AppColors.primaryGreen),
          const SizedBox(height: 4),
          Text(value, style: AppTextStyles.cardTitle),
          const SizedBox(height: 2),
          Text(label, style: AppTextStyles.cardSubtitle),
        ],
      ),
    );
  }

  /// Selalu ditampilkan. "--" bila belum terhubung / perangkat offline.
  Widget _statistik(PerangkatStatus s, bool siap, bool menyala) {
    // Kosong ("--") sampai pompa dinyalakan; setelah itu terisi otomatis,
    // dan setelah pompa mati tetap menampilkan hasil sesi terakhir.
    final terisi = menyala || MqttService.instance.pernahMenyala.value;
    final waktu = terisi ? _fmt(s.berjalanDetik) : '--';
    final total = terisi ? '${s.literSesi.toStringAsFixed(2)} L' : '--';
    final debit = !terisi
        ? '--'
        : '${(menyala ? s.flowLpm : 0.0).toStringAsFixed(2)} L/mnt';
    return Opacity(
      // Agak redup bila belum terhubung, tapi tetap terlihat.
      opacity: siap ? 1.0 : 0.5,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 12),
          const Divider(height: 1),
          const SizedBox(height: 12),
          Row(
            children: [
              _stat(Icons.timer_outlined, 'Waktu', waktu),
              _stat(Icons.opacity, 'Total air', total),
              _stat(Icons.speed, 'Debit', debit),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            terisi
                ? 'Akumulasi: ${s.literTotal.toStringAsFixed(2)} L'
                : 'Akumulasi: --',
            style: AppTextStyles.cardSubtitle,
          ),
        ],
      ),
    );
  }

  Widget _tombolKalibrasi(BuildContext context, bool siap) {
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: siap
            ? () => showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  useSafeArea: true,
                  backgroundColor: Colors.transparent,
                  builder: (_) => const _KalibrasiSheet(),
                )
            : null,
        style: TextButton.styleFrom(
          padding: EdgeInsets.zero,
          minimumSize: const Size(0, 36),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        icon: Icon(Icons.tune,
            size: 16,
            color: siap ? AppColors.primaryGreen : AppColors.textSecondary),
        label: Text(
          'Kalibrasi sensor aliran',
          style: TextStyle(
            color: siap ? AppColors.primaryGreen : AppColors.textSecondary,
            fontSize: 12,
            fontFamily: 'Plus Jakarta Sans',
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final svc = MqttService.instance;
    return ListenableBuilder(
      listenable: Listenable.merge(
          [svc.link, svc.perangkatOnline, svc.status, svc.pernahMenyala]),
      builder: (context, _) {
        // Tidak nullable: pakai nilai kosong bila belum ada data dari ESP32.
        final s = svc.status.value ?? PerangkatStatus.kosong;
        final siap =
            svc.link.value == MqttLink.terhubung && svc.perangkatOnline.value;
        final menyala = siap && s.pompa;

        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: AppColors.cardBackground,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.mintGreen,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.water_drop_outlined,
                        color: AppColors.primaryGreen, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Siram Manual',
                            style: AppTextStyles.cardTitle),
                        const SizedBox(height: 2),
                        Text(
                          _subtitle(
                              svc.link.value, svc.perangkatOnline.value, s),
                          style: AppTextStyles.cardSubtitle,
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    value: menyala,
                    // null = nonaktif bila perangkat/broker tidak tersedia
                    onChanged: siap
                        ? (v) => v
                            ? svc.pompaNyala(MqttService.manualMenit)
                            : svc.pompaMati()
                        : null,
                    activeThumbColor: Colors.white,
                    activeTrackColor: AppColors.toggleActive,
                    inactiveThumbColor: Colors.white,
                    inactiveTrackColor: AppColors.toggleInactive,
                  ),
                ],
              ),
              _statistik(s, siap, menyala),
              _tombolKalibrasi(context, siap),
            ],
          ),
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Bottom sheet kalibrasi sensor aliran
// ─────────────────────────────────────────────────────────────────────────────
class _KalibrasiSheet extends StatefulWidget {
  const _KalibrasiSheet();

  @override
  State<_KalibrasiSheet> createState() => _KalibrasiSheetState();
}

class _KalibrasiSheetState extends State<_KalibrasiSheet> {
  final _svc = MqttService.instance;
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  double? get _liter {
    final v = double.tryParse(_ctrl.text.trim().replaceAll(',', '.'));
    return (v != null && v > 0.05 && v <= 100) ? v : null;
  }

  Widget _baris(String label, String nilai) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label, style: AppTextStyles.cardSubtitle)),
          Text(nilai, style: AppTextStyles.cardTitle),
        ],
      ),
    );
  }

  void _terapkan(double liter) {
    final messenger = ScaffoldMessenger.of(context);
    final terkirim = _svc.kalibrasiDenganLiter(liter);
    Navigator.pop(context);
    messenger.showSnackBar(SnackBar(
      content: Text(terkirim
          ? 'Kalibrasi dikirim ke perangkat'
          : 'Gagal mengirim, perangkat belum terhubung'),
    ));
  }

  void _kembalikan() {
    final messenger = ScaffoldMessenger.of(context);
    _svc.kalibrasiReset();
    Navigator.pop(context);
    messenger.showSnackBar(
      const SnackBar(content: Text('Faktor dikembalikan ke bawaan')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final keyboard = mq.viewInsets.bottom;
    final navBar = mq.viewPadding.bottom; // tombol navigasi HP
    final bottomInset = keyboard > navBar ? keyboard : navBar;

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + bottomInset),
      child: SingleChildScrollView(
        child: ListenableBuilder(
          listenable: Listenable.merge([_svc.status, _ctrl]),
          builder: (context, _) {
            final s = _svc.status.value ?? PerangkatStatus.kosong;
            final pulsa = s.pulsaSesi;
            final faktor = s.pulsaPerLiter;
            final terbaca = faktor > 0 ? pulsa / faktor : 0.0;
            final liter = _liter;
            final faktorBaru =
                (liter != null && pulsa >= 100) ? pulsa / liter : null;
            final wajar =
                faktorBaru != null && faktorBaru >= 50 && faktorBaru <= 5000;
            final bisa = s.dukungKalibrasi && !s.pompa && wajar;

            String? petunjuk;
            if (!s.dukungKalibrasi) {
              petunjuk =
                  'Sketch ESP32 belum mendukung kalibrasi. Upload sketch.ino '
                  'terbaru ke ESP32, lalu buka form ini lagi.';
            } else if (s.pompa) {
              petunjuk = 'Matikan pompa dulu, lalu isi volume air yang tertampung.';
            } else if (pulsa < 100) {
              petunjuk =
                  'Belum ada data. Nyalakan Siram Manual, tampung air dari '
                  'selang (sekitar 1 liter atau lebih), lalu matikan.';
            } else if (liter != null && !wajar) {
              petunjuk = 'Hasil di luar batas wajar. Periksa volume yang diisi.';
            }

            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 12),
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.sliderTrack,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const Text('Kalibrasi sensor aliran',
                    style: AppTextStyles.sectionTitle),
                const SizedBox(height: 6),
                const Text(
                  '1. Nyalakan Siram Manual dan tampung air ke wadah ukur.\n'
                  '2. Matikan pompa setelah terkumpul (minimal sekitar 1 liter).\n'
                  '3. Ukur volume sebenarnya, isi di bawah, lalu terapkan.',
                  style: AppTextStyles.cardSubtitle,
                ),
                const SizedBox(height: 18),
                _baris('Faktor saat ini', '${faktor.toStringAsFixed(1)} pulsa/L'),
                _baris('Pulsa sesi terakhir', '$pulsa'),
                _baris('Terbaca sensor', '${terbaca.toStringAsFixed(2)} L'),
                const SizedBox(height: 14),
                const Text('Volume sebenarnya', style: AppTextStyles.cardTitle),
                const SizedBox(height: 10),
                TextField(
                  controller: _ctrl,
                  enabled: !s.pompa,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                    LengthLimitingTextInputFormatter(6),
                  ],
                  style: const TextStyle(
                      color: AppColors.primaryGreen,
                      fontSize: 22,
                      fontFamily: 'Plus Jakarta Sans',
                      fontWeight: FontWeight.w700),
                  decoration: InputDecoration(
                    hintText: 'Contoh: 1.5',
                    hintStyle: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 16,
                        fontFamily: 'Plus Jakarta Sans',
                        fontWeight: FontWeight.w500),
                    suffixText: 'liter',
                    suffixStyle: const TextStyle(
                        color: AppColors.primaryGreen,
                        fontSize: 15,
                        fontFamily: 'Plus Jakarta Sans',
                        fontWeight: FontWeight.w600),
                    prefixIcon: const Icon(Icons.opacity,
                        color: AppColors.primaryGreen),
                    filled: true,
                    fillColor: AppColors.mintGreen,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 16),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(
                          color: AppColors.primaryGreen, width: 1.5),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                if (faktorBaru != null && wajar)
                  Text('Faktor baru: ${faktorBaru.toStringAsFixed(1)} pulsa/L',
                      style: AppTextStyles.cardTitle),
                if (petunjuk != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(petunjuk, style: AppTextStyles.hint),
                  ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    onPressed: bisa ? () => _terapkan(liter!) : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryGreen,
                      disabledBackgroundColor: AppColors.sliderTrack,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                      elevation: 0,
                    ),
                    child: const Text(
                      'Terapkan Kalibrasi',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontFamily: 'Plus Jakarta Sans',
                          fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Center(
                  child: TextButton(
                    onPressed: s.pompa ? null : _kembalikan,
                    child: const Text(
                      'Kembalikan ke bawaan (450 pulsa/L)',
                      style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                          fontFamily: 'Plus Jakarta Sans',
                          fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}