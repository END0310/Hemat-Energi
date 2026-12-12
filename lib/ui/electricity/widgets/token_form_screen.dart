import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../config/app_constants.dart';
import '../../../domain/models/token_purchase.dart';
import '../../../utils/formatters.dart';
import '../../auth/view_models/auth_view_model.dart';
import '../view_models/electricity_view_model.dart';

class TokenFormScreen extends StatefulWidget {
  final TokenPurchase? existingToken;

  const TokenFormScreen({super.key, this.existingToken});

  @override
  State<TokenFormScreen> createState() => _TokenFormScreenState();
}

class _TokenFormScreenState extends State<TokenFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late DateTime _selectedDateTime;
  final _nominalController = TextEditingController();
  final _kwhController = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (widget.existingToken != null) {
      _selectedDateTime = widget.existingToken!.tanggalWaktu;
      _nominalController.text =
          AppFormatters.formatThousands(widget.existingToken!.nominal);
      _kwhController.text = AppFormatters.formatKwh(
        widget.existingToken!.kwhToken,
      ).replaceAll('.', ',');
    } else {
      _selectedDateTime = DateTime.now();
    }
  }

  @override
  void dispose() {
    _nominalController.dispose();
    _kwhController.dispose();
    super.dispose();
  }

  Future<void> _pickDateTime() async {
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: _selectedDateTime,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );

    if (pickedDate != null && mounted) {
      final pickedTime = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.fromDateTime(_selectedDateTime),
      );

      if (pickedTime != null && mounted) {
        setState(() {
          _selectedDateTime = DateTime(
            pickedDate.year,
            pickedDate.month,
            pickedDate.day,
            pickedTime.hour,
            pickedTime.minute,
          );
        });
      } else {
        setState(() {
          _selectedDateTime = DateTime(
            pickedDate.year,
            pickedDate.month,
            pickedDate.day,
            _selectedDateTime.hour,
            _selectedDateTime.minute,
          );
        });
      }
    }
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final auth = context.read<AuthProvider>();
    final electricity = context.read<ElectricityProvider>();
    if (electricity.isLoading) return;

    final userId = auth.currentUser!.id!;
    final nominalText = _nominalController.text
        .replaceAll('.', '')
        .replaceAll(',', '')
        .trim();
    final kwhText = _kwhController.text.replaceAll(',', '.').trim();

    final nominal = double.parse(nominalText);
    final kwh = double.parse(kwhText);

    bool success;
    if (widget.existingToken != null) {
      final updated = widget.existingToken!.copyWith(
        tanggalWaktu: _selectedDateTime,
        nominal: nominal,
        kwhToken: kwh,
      );
      success = await electricity.updateTokenPurchase(updated);
    } else {
      success = await electricity.addTokenPurchase(
        userId: userId,
        tanggalWaktu: _selectedDateTime,
        nominal: nominal,
        kwhToken: kwh,
      );
    }

    if (!mounted) return;

    if (success) {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.existingToken != null
                ? 'Transaksi token berhasil diperbarui!'
                : 'Transaksi token berhasil disimpan!',
          ),
          backgroundColor: AppConstants.primaryGreen,
        ),
      );
    } else if (electricity.errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(electricity.errorMessage!),
          backgroundColor: AppConstants.errorRed,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.existingToken != null;
    final electricity = context.watch<ElectricityProvider>();

    return Scaffold(
      backgroundColor: AppConstants.background,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(64),
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(
              bottom: BorderSide(color: AppConstants.borderLight, width: 1),
            ),
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(
                      Icons.arrow_back,
                      color: AppConstants.textPrimary,
                    ),
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    isEditing ? 'Ubah token' : 'Tambah token',
                    style: const TextStyle(
                      color: AppConstants.textPrimary,
                      fontSize: 18,
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Tanggal transaksi',
                style: TextStyle(
                  color: AppConstants.textPrimary,
                  fontSize: 12,
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              InkWell(
                onTap: _pickDateTime,
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppConstants.borderInput),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        AppFormatters.formatDateTime(_selectedDateTime),
                        style: const TextStyle(
                          color: AppConstants.textPrimary,
                          fontSize: 13,
                          fontFamily: 'Inter',
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Icon(
                        Icons.calendar_today_outlined,
                        size: 18,
                        color: AppConstants.textMuted,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),

              const Text(
                'Nominal token',
                style: TextStyle(
                  color: AppConstants.textPrimary,
                  fontSize: 12,
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              TextFormField(
                controller: _nominalController,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
                inputFormatters: [
                  ThousandsSeparatorInputFormatter(),
                ],
                style: const TextStyle(
                  color: AppConstants.textPrimary,
                  fontSize: 13,
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w600,
                ),
                decoration: const InputDecoration(
                  hintText: '50.000',
                  prefixText: 'Rp ',
                  prefixStyle: TextStyle(
                    color: AppConstants.textSecondary,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                validator: (val) {
                  final raw = (val ?? '')
                      .replaceAll('.', '')
                      .replaceAll(',', '')
                      .trim();
                  final numVal = double.tryParse(raw);
                  if (numVal == null || numVal <= 0) {
                    return 'Nominal token harus lebih besar dari 0.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 18),

              const Text(
                'kWh yang diperoleh',
                style: TextStyle(
                  color: AppConstants.textPrimary,
                  fontSize: 12,
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              TextFormField(
                controller: _kwhController,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _save(),
                style: const TextStyle(
                  color: AppConstants.textPrimary,
                  fontSize: 13,
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w600,
                ),
                decoration: const InputDecoration(
                  hintText: 'Contoh: 33,7',
                  suffixText: 'kWh',
                  suffixStyle: TextStyle(
                    color: AppConstants.textMuted,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                validator: (val) {
                  final raw = (val ?? '').replaceAll(',', '.').trim();
                  final numVal = double.tryParse(raw);
                  if (numVal == null || numVal <= 0) {
                    return 'kWh yang diperoleh harus lebih besar dari 0.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),

              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F2),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppConstants.borderLight),
                ),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.info_outline,
                      size: 20,
                      color: AppConstants.textSecondary,
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Masukkan jumlah kWh sesuai informasi pada transaksi token Anda. Tidak perlu menghitungnya sendiri.',
                        style: TextStyle(
                          color: AppConstants.textSecondary,
                          fontSize: 11,
                          fontFamily: 'Inter',
                          height: 1.45,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 32),

              SizedBox(
                width: double.infinity,
                height: 44,
                child: ElevatedButton(
                  onPressed: electricity.isLoading ? null : _save,
                  child: electricity.isLoading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor:
                                AlwaysStoppedAnimation<Color>(Colors.white),
                          ),
                        )
                      : Text(
                          isEditing ? 'Perbarui Token' : 'Simpan Token',
                          style: const TextStyle(
                            fontSize: 13,
                            fontFamily: 'Inter',
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
