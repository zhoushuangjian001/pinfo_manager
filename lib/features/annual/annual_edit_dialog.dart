import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/session/package_session.dart';
import '../../application/annual/annual_models.dart';
import '../../application/annual/annual_service.dart';
import '../../application/people/person_options.dart';

const _socialPaymentSources = ['个人缴费', '单位缴费', '政府代缴', '集体补助', '亲属代缴', '其他'];

class AnnualEditDialog extends ConsumerStatefulWidget {
  const AnnualEditDialog({
    super.key,
    required this.record,
    this.filter,
    this.onChanged,
  });

  final AnnualPersonRecord record;
  final AnnualRecordFilter? filter;
  final VoidCallback? onChanged;

  @override
  ConsumerState<AnnualEditDialog> createState() => _AnnualEditDialogState();
}

class _AnnualEditDialogState extends ConsumerState<AnnualEditDialog> {
  late bool _saveMedical;
  late bool _saveSocial;
  late String _medicalStatus;
  late String _socialStatus;
  late String _securityType;
  late String _socialPaymentSource;
  late final TextEditingController _paidAtController;
  late final TextEditingController _amountController;
  late final TextEditingController _medicalPlaceController;
  late final TextEditingController _exemptReasonController;
  late final TextEditingController _socialPlaceController;
  late final TextEditingController _socialRemarkController;
  String? _error;
  var _isSaving = false;

  @override
  void initState() {
    super.initState();
    final medical = widget.record.medicalRecord;
    final social = widget.record.socialSecurityRecord;
    _saveMedical = medical != null || social == null;
    _saveSocial = social != null || medical == null;
    _medicalStatus = _supportedValue(
      medical?.status,
      AnnualRecordOptions.medicalStatuses,
      fallback: 'pending',
    );
    _socialStatus = _supportedValue(
      social?.status,
      AnnualRecordOptions.socialStatuses,
      fallback: 'pending',
    );
    _securityType = _nonBlankValue(
      social?.securityType ?? widget.record.securityType,
      fallback: AnnualRecordOptions.defaultSecurityType,
    );
    _paidAtController = TextEditingController(text: medical?.paidAt ?? '');
    _amountController = TextEditingController(
      text: _formatCents(medical?.amountCents, emptyForNull: true),
    );
    _medicalPlaceController = TextEditingController(
      text: medical?.paymentPlace ?? '',
    );
    _exemptReasonController = TextEditingController(
      text: medical?.exemptReason ?? '',
    );
    _socialPlaceController = TextEditingController(
      text: social?.paymentPlace ?? '',
    );
    _socialPaymentSource = social?.paymentSource?.trim() ?? '';
    _socialRemarkController = TextEditingController(text: social?.remark ?? '');
  }

  @override
  void dispose() {
    _paidAtController.dispose();
    _amountController.dispose();
    _medicalPlaceController.dispose();
    _exemptReasonController.dispose();
    _socialPlaceController.dispose();
    _socialRemarkController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mediaSize = MediaQuery.sizeOf(context);
    final availableContentWidth = mediaSize.width - 80;
    final dialogWidth = availableContentWidth.clamp(280.0, 760.0);
    final availableContentHeight = mediaSize.height - 180;
    final dialogHeight = availableContentHeight.clamp(240.0, 680.0);
    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(24, 22, 24, 0),
      contentPadding: const EdgeInsets.fromLTRB(24, 18, 24, 8),
      actionsPadding: const EdgeInsets.fromLTRB(24, 10, 24, 20),
      title: _DialogIdentity(record: widget.record),
      content: SizedBox(
        width: dialogWidth,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: dialogHeight),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _RecordFormSection(
                  icon: Icons.health_and_safety_outlined,
                  title: '城乡居民医疗保险',
                  subtitle: widget.record.medicalRecord == null
                      ? '本年度尚未录入'
                      : '已有记录，可直接更新',
                  enabled: _saveMedical,
                  onEnabledChanged: _isSaving
                      ? null
                      : (value) => setState(() => _saveMedical = value),
                  onDelete: widget.record.medicalRecord == null || _isSaving
                      ? null
                      : _deleteMedical,
                  child: _buildMedicalFields(),
                ),
                const SizedBox(height: 14),
                _RecordFormSection(
                  icon: Icons.account_balance_outlined,
                  title: _securityType,
                  subtitle: widget.record.socialSecurityRecord == null
                      ? '本年度尚未录入'
                      : '已有记录，可直接更新',
                  enabled: _saveSocial,
                  onEnabledChanged: _isSaving
                      ? null
                      : (value) => setState(() => _saveSocial = value),
                  onDelete:
                      widget.record.socialSecurityRecord == null || _isSaving
                      ? null
                      : _deleteSocial,
                  child: _buildSocialFields(),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.errorContainer,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Icon(
                            Icons.error_outline_rounded,
                            color: Theme.of(context).colorScheme.error,
                          ),
                          const SizedBox(width: 10),
                          Expanded(child: Text(_error!)),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton.icon(
          onPressed: _isSaving ? null : _save,
          icon: const Icon(Icons.save_rounded),
          label: Text(_isSaving ? '保存中' : '保存'),
        ),
      ],
    );
  }

  Widget _buildMedicalFields() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final fieldWidth = constraints.maxWidth < 560
            ? constraints.maxWidth
            : (constraints.maxWidth - 12) / 2;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            SizedBox(
              width: fieldWidth,
              child: DropdownButtonFormField<String>(
                initialValue: _medicalStatus,
                decoration: const InputDecoration(labelText: '医保状态'),
                items: [
                  for (final status in AnnualRecordOptions.medicalStatuses)
                    DropdownMenuItem(
                      value: status,
                      child: Text(AnnualRecordOptions.statusLabel(status)),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _medicalStatus = value);
                },
              ),
            ),
            SizedBox(
              width: fieldWidth,
              child: TextField(
                controller: _paidAtController,
                readOnly: true,
                enableInteractiveSelection: false,
                onTap: _isSaving ? null : _pickPaidAt,
                decoration: InputDecoration(
                  labelText: '缴费日期',
                  hintText: '选择日期',
                  prefixIcon: const Icon(Icons.calendar_today_outlined),
                  suffixIcon: _paidAtController.text.trim().isEmpty
                      ? null
                      : IconButton(
                          tooltip: '清除缴费日期',
                          onPressed: _isSaving
                              ? null
                              : () => setState(_paidAtController.clear),
                          icon: const Icon(Icons.close_rounded, size: 18),
                        ),
                ),
              ),
            ),
            SizedBox(
              width: fieldWidth,
              child: TextField(
                controller: _amountController,
                decoration: const InputDecoration(
                  labelText: '缴费金额',
                  prefixText: '¥ ',
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
              ),
            ),
            SizedBox(
              width: fieldWidth,
              child: TextField(
                controller: _medicalPlaceController,
                decoration: const InputDecoration(
                  labelText: '缴费地',
                  prefixIcon: Icon(Icons.place_outlined),
                ),
              ),
            ),
            SizedBox(
              width: constraints.maxWidth,
              child: TextField(
                controller: _exemptReasonController,
                decoration: const InputDecoration(labelText: '备注'),
                maxLines: 2,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildSocialFields() {
    final hasExistingSocialRecord = widget.record.socialSecurityRecord != null;
    final securityTypes = <String>[
      ...AnnualRecordOptions.securityTypes,
      if (!AnnualRecordOptions.securityTypes.contains(_securityType))
        _securityType,
    ];
    final paymentSources = <String>[
      ..._socialPaymentSources,
      if (_socialPaymentSource.isNotEmpty &&
          !_socialPaymentSources.contains(_socialPaymentSource))
        _socialPaymentSource,
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final fieldWidth = constraints.maxWidth < 560
            ? constraints.maxWidth
            : (constraints.maxWidth - 12) / 2;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            SizedBox(
              width: fieldWidth,
              child: DropdownButtonFormField<String>(
                initialValue: _securityType,
                decoration: const InputDecoration(labelText: '社保险种'),
                items: [
                  for (final type in securityTypes)
                    DropdownMenuItem(value: type, child: Text(type)),
                ],
                onChanged: hasExistingSocialRecord
                    ? null
                    : (value) {
                        if (value != null) {
                          setState(() => _securityType = value);
                        }
                      },
              ),
            ),
            SizedBox(
              width: fieldWidth,
              child: DropdownButtonFormField<String>(
                initialValue: _socialStatus,
                decoration: const InputDecoration(labelText: '社保状态'),
                items: [
                  for (final status in AnnualRecordOptions.socialStatuses)
                    DropdownMenuItem(
                      value: status,
                      child: Text(AnnualRecordOptions.statusLabel(status)),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _socialStatus = value);
                },
              ),
            ),
            SizedBox(
              width: fieldWidth,
              child: TextField(
                controller: _socialPlaceController,
                decoration: const InputDecoration(
                  labelText: '缴费地',
                  prefixIcon: Icon(Icons.place_outlined),
                ),
              ),
            ),
            SizedBox(
              width: fieldWidth,
              child: DropdownButtonFormField<String>(
                initialValue: _socialPaymentSource,
                isExpanded: true,
                decoration: const InputDecoration(labelText: '缴费资金来源（选填）'),
                items: [
                  const DropdownMenuItem(value: '', child: Text('未填写')),
                  for (final source in paymentSources)
                    DropdownMenuItem(value: source, child: Text(source)),
                ],
                onChanged: _isSaving
                    ? null
                    : (value) =>
                          setState(() => _socialPaymentSource = value ?? ''),
              ),
            ),
            SizedBox(
              width: constraints.maxWidth,
              child: TextField(
                controller: _socialRemarkController,
                decoration: const InputDecoration(labelText: '备注'),
                maxLines: 2,
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _save() async {
    final writeContext = ref.read(currentWriteContextProvider);
    if (writeContext == null) return;
    if (!_saveMedical && !_saveSocial) {
      setState(() => _error = '请选择要保存的记录');
      return;
    }

    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      final service = ref.read(annualServiceProvider);
      if (_saveMedical) {
        await service.upsertMedicalRecord(
          writeContext,
          UpsertMedicalRecordInput(
            personId: widget.record.personId,
            year: widget.record.year,
            status: _medicalStatus,
            paidAt: _paidAtController.text,
            amountCents: _parseYuanToCents(_amountController.text),
            paymentPlace: _medicalPlaceController.text,
            exemptReason: _exemptReasonController.text,
          ),
        );
      }
      if (_saveSocial) {
        await service.upsertSocialSecurityRecord(
          writeContext,
          UpsertSocialSecurityRecordInput(
            personId: widget.record.personId,
            year: widget.record.year,
            securityType: _securityType,
            status: _socialStatus,
            paymentPlace: _socialPlaceController.text,
            paymentSource: _socialPaymentSource,
            remark: _socialRemarkController.text,
          ),
        );
      }
      _invalidateAnnualProviders();
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _error = '$error';
        });
      }
    }
  }

  Future<void> _pickPaidAt() async {
    final firstDate = DateTime(widget.record.year);
    final lastDate = DateTime(widget.record.year, 12, 31);
    final currentValue = DateTime.tryParse(_paidAtController.text.trim());
    final today = DateUtils.dateOnly(DateTime.now());
    final fallbackDate = today.isBefore(firstDate)
        ? firstDate
        : today.isAfter(lastDate)
        ? lastDate
        : today;
    final initialDate =
        currentValue != null &&
            !currentValue.isBefore(firstDate) &&
            !currentValue.isAfter(lastDate)
        ? currentValue
        : fallbackDate;
    final selected = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
      helpText: '选择 ${widget.record.year} 年缴费日期',
      cancelText: '取消',
      confirmText: '确定',
    );
    if (selected == null || !mounted) return;
    setState(() => _paidAtController.text = _formatIsoDate(selected));
  }

  Future<void> _deleteMedical() async {
    final confirmed = await _confirmDelete('确认删除该医保记录？');
    if (!confirmed) return;
    final writeContext = ref.read(currentWriteContextProvider);
    if (writeContext == null) return;

    setState(() => _isSaving = true);
    try {
      await ref
          .read(annualServiceProvider)
          .deleteMedicalRecord(
            writeContext,
            personId: widget.record.personId,
            year: widget.record.year,
          );
      _invalidateAnnualProviders();
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _error = '$error';
        });
      }
    }
  }

  Future<void> _deleteSocial() async {
    final confirmed = await _confirmDelete('确认删除该社保记录？');
    if (!confirmed) return;
    final writeContext = ref.read(currentWriteContextProvider);
    if (writeContext == null) return;

    setState(() => _isSaving = true);
    try {
      await ref
          .read(annualServiceProvider)
          .deleteSocialSecurityRecord(
            writeContext,
            personId: widget.record.personId,
            year: widget.record.year,
            securityType:
                widget.record.socialSecurityRecord?.securityType ??
                widget.record.securityType,
          );
      _invalidateAnnualProviders();
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _error = '$error';
        });
      }
    }
  }

  Future<bool> _confirmDelete(String message) async {
    final colors = Theme.of(context).colorScheme;
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除记录'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: colors.error,
              foregroundColor: colors.onError,
            ),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  void _invalidateAnnualProviders() {
    final filter = widget.filter;
    if (filter != null) {
      ref.invalidate(annualRecordsProvider(filter));
    }
    ref.invalidate(personAnnualRecordsProvider(widget.record.personId));
    widget.onChanged?.call();
  }
}

class _DialogIdentity extends StatelessWidget {
  const _DialogIdentity({required this.record});

  final AnnualPersonRecord record;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: colors.primaryContainer,
            borderRadius: BorderRadius.circular(7),
          ),
          child: SizedBox.square(
            dimension: 42,
            child: Icon(
              Icons.edit_calendar_outlined,
              color: colors.onPrimaryContainer,
              size: 22,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${record.personName}的年度记录',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(
                '${record.year} 年 · ${record.villageName} · ${PersonOptions.populationStatusLabel(record.populationStatus)}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RecordFormSection extends StatelessWidget {
  const _RecordFormSection({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.enabled,
    required this.onEnabledChanged,
    required this.onDelete,
    required this.child,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool enabled;
  final ValueChanged<bool>? onEnabledChanged;
  final VoidCallback? onDelete;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: enabled
            ? colors.surfaceContainerLowest
            : colors.surfaceContainerLow,
        border: Border.all(
          color: enabled
              ? colors.primary.withValues(alpha: 0.45)
              : colors.outlineVariant,
        ),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  icon,
                  size: 21,
                  color: enabled ? colors.primary : colors.onSurfaceVariant,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: theme.textTheme.titleSmall),
                      const SizedBox(height: 2),
                      Text(subtitle, style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
                if (onDelete != null)
                  IconButton(
                    tooltip: '删除此项记录',
                    onPressed: onDelete,
                    color: colors.error,
                    icon: const Icon(Icons.delete_outline_rounded),
                  ),
                Checkbox(
                  value: enabled,
                  onChanged: onEnabledChanged == null
                      ? null
                      : (value) => onEnabledChanged!(value ?? false),
                ),
              ],
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              child: enabled
                  ? Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: child,
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }
}

String _formatCents(int? cents, {bool emptyForNull = false}) {
  if (cents == null) return emptyForNull ? '' : '-';
  final yuan = cents ~/ 100;
  final fen = (cents % 100).toString().padLeft(2, '0');
  return fen == '00' ? '$yuan' : '$yuan.$fen';
}

String _formatIsoDate(DateTime value) {
  final month = value.month.toString().padLeft(2, '0');
  final day = value.day.toString().padLeft(2, '0');
  return '${value.year}-$month-$day';
}

int? _parseYuanToCents(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) return null;
  final match = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$').firstMatch(trimmed);
  if (match == null) {
    throw const AnnualException('金额必须为非负数字，最多保留两位小数');
  }
  final yuan = int.parse(match.group(1)!);
  final fenText = (match.group(2) ?? '').padRight(2, '0');
  final fen = fenText.isEmpty ? 0 : int.parse(fenText);
  return yuan * 100 + fen;
}

String _supportedValue(
  String? value,
  List<String> supportedValues, {
  required String fallback,
}) {
  final normalized = value?.trim();
  return normalized != null && supportedValues.contains(normalized)
      ? normalized
      : fallback;
}

String _nonBlankValue(String? value, {required String fallback}) {
  final normalized = value?.trim();
  return normalized == null || normalized.isEmpty ? fallback : normalized;
}
