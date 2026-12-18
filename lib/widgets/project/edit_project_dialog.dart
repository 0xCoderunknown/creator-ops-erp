import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../config/agency_config.dart';
import '../../domain/app_enums.dart';
import '../../domain/froyo_rules.dart';
import '../../engines/revenue_engine.dart';
import '../../models/campaign_model.dart';
import '../../models/project_model.dart';
import '../../providers/project_provider.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';
import '../../utils/validators.dart';

/// Dialog for editing project financials, client advance payments, deadline, and status.
class EditProjectDialog extends StatefulWidget {
  final Project project;
  final List<Campaign> campaigns;

  const EditProjectDialog({
    super.key,
    required this.project,
    required this.campaigns,
  });

  @override
  State<EditProjectDialog> createState() => _EditProjectDialogState();
}

class _EditProjectDialogState extends State<EditProjectDialog> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameCtrl;
  late TextEditingController _leadNameCtrl;
  late TextEditingController _durationCtrl;
  late TextEditingController _baseBudgetCtrl;
  late TextEditingController _gmvBudgetCtrl;
  late TextEditingController _advanceCtrl;

  late DealType _dealType;
  late BillingModel _billingModel;
  late ProjectStatus _status;
  late bool _isGstExclusive;
  late DateTime _deadline;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final p = widget.project;
    _nameCtrl = TextEditingController(text: p.projectName);
    _leadNameCtrl = TextEditingController(text: p.leadName);
    _durationCtrl = TextEditingController(text: p.durationMonths.toString());
    _baseBudgetCtrl = TextEditingController(
      text: p.baseBudget.toStringAsFixed(0),
    );
    _gmvBudgetCtrl = TextEditingController(
      text: p.gmvBudget.toStringAsFixed(0),
    );
    _advanceCtrl = TextEditingController(
      text: p.advanceReceived.toStringAsFixed(0),
    );
    _dealType = p.dealType;
    _billingModel = p.billingModel;
    _status = p.status;
    _isGstExclusive = p.isGstExclusive;
    _deadline = p.deadline;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _leadNameCtrl.dispose();
    _durationCtrl.dispose();
    _baseBudgetCtrl.dispose();
    _gmvBudgetCtrl.dispose();
    _advanceCtrl.dispose();
    super.dispose();
  }

  double get _totalCreatorAdvancesPaid {
    double sum = 0.0;
    for (final camp in widget.campaigns) {
      for (final ac in camp.assignedCreators) {
        sum += ac.advancePaid;
      }
    }
    return sum;
  }

  double _previewEffectiveBudget() {
    if (_dealType == DealType.prGift) return 0.0;
    final base = double.tryParse(_baseBudgetCtrl.text) ?? 0.0;
    final months = _billingModel == BillingModel.retainer
        ? (int.tryParse(_durationCtrl.text) ?? 1).clamp(1, 120)
        : 1;
    final contract = base * months;
    return _isGstExclusive
        ? contract * (1 + RevenueEngine.currentGstRate)
        : contract;
  }

  Future<void> _pickDeadline() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _deadline,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365 * 3)),
    );
    if (picked != null && mounted) {
      setState(() => _deadline = picked);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    final updated = widget.project.copyWith(
      projectName: _nameCtrl.text.trim(),
      leadName: _leadNameCtrl.text.trim(),
      dealType: _dealType,
      status: _status,
      deadline: _deadline,
      billingModel: _dealType == DealType.prGift
          ? BillingModel.oneOff
          : _billingModel,
      durationMonths: _billingModel == BillingModel.retainer
          ? (int.tryParse(_durationCtrl.text) ?? 1).clamp(1, 120)
          : 1,
      baseBudget: _dealType == DealType.prGift
          ? 0.0
          : (double.tryParse(_baseBudgetCtrl.text) ?? 0.0),
      gmvBudget: double.tryParse(_gmvBudgetCtrl.text) ?? 0.0,
      isGstExclusive: _dealType == DealType.prGift ? false : _isGstExclusive,
      advanceReceived: _dealType == DealType.prGift
          ? 0.0
          : (double.tryParse(_advanceCtrl.text) ?? 0.0),
    );

    if (_status == ProjectStatus.completed ||
        _status == ProjectStatus.archived) {
      final audit = FroyoRules.canArchiveProject(updated, widget.campaigns);
      if (!audit.isValid) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(audit.message),
            backgroundColor: AppTheme.warning,
          ),
        );
        return;
      }
    }

    setState(() => _isSaving = true);
    try {
      final advanceChanged =
          (updated.advanceReceived - widget.project.advanceReceived).abs() >
          0.01;
      await context.read<ProjectProvider>().updateProjectWithAudit(
        updated,
        action: advanceChanged ? 'CLIENT_PAYMENT_UPDATED' : 'PROJECT_UPDATED',
        type: advanceChanged ? LogType.finance : LogType.project,
        amount: advanceChanged ? updated.advanceReceived : null,
        note: advanceChanged
            ? 'Client advance updated from ${AppFormatters.inr(widget.project.advanceReceived)} to ${AppFormatters.inr(updated.advanceReceived)}.'
            : 'Updated project details (${updated.status.value}).',
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to save project: $e'),
          backgroundColor: AppTheme.error,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isPrGift = _dealType == DealType.prGift;
    final minAdvance = _totalCreatorAdvancesPaid;
    final taxPct = (AgencyConfig.taxRate * 100).toStringAsFixed(0);

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      backgroundColor: Colors.white,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 620,
          maxHeight: (MediaQuery.sizeOf(context).height * 0.9).clamp(0, 760),
        ),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.all(24),
                child: Row(
                  children: [
                    const Icon(
                      Icons.edit_note_rounded,
                      color: AppTheme.primaryPurple,
                    ),
                    const SizedBox(width: 10),
                    const Text(
                      'Edit Project & Payments',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryDark,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextFormField(
                        controller: _nameCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Project Name *',
                        ),
                        validator: (v) =>
                            Validators.validateRequired(v, 'Project Name'),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _leadNameCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Client Contact / Lead',
                              ),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: DropdownButtonFormField<ProjectStatus>(
                              initialValue: _status,
                              decoration: const InputDecoration(
                                labelText: 'Status',
                              ),
                              items: ProjectStatus.values
                                  .map(
                                    (s) => DropdownMenuItem(
                                      value: s,
                                      child: Text(s.value),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (v) {
                                if (v != null) setState(() => _status = v);
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<DealType>(
                              initialValue: _dealType,
                              decoration: const InputDecoration(
                                labelText: 'Deal Type',
                              ),
                              items: DealType.values
                                  .map(
                                    (d) => DropdownMenuItem(
                                      value: d,
                                      child: Text(d.value),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (v) {
                                if (v != null) setState(() => _dealType = v);
                              },
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: DropdownButtonFormField<BillingModel>(
                              initialValue: _billingModel,
                              decoration: const InputDecoration(
                                labelText: 'Billing Model',
                              ),
                              items: isPrGift
                                  ? null
                                  : BillingModel.values
                                        .map(
                                          (b) => DropdownMenuItem(
                                            value: b,
                                            child: Text(b.value),
                                          ),
                                        )
                                        .toList(),
                              onChanged: (v) {
                                if (v != null) {
                                  setState(() => _billingModel = v);
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                      if (_billingModel == BillingModel.retainer &&
                          !isPrGift) ...[
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _durationCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Duration (Months) *',
                          ),
                          validator: (v) => (int.tryParse(v ?? '') ?? 0) >= 1
                              ? null
                              : 'Enter at least 1 month',
                        ),
                      ],
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _baseBudgetCtrl,
                              enabled: !isPrGift,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText:
                                    'Cash Budget (${AgencyConfig.currencySymbol})',
                              ),
                              validator: (v) {
                                if (isPrGift) return null;
                                final val = double.tryParse(v ?? '');
                                if (val == null || val < 0) {
                                  return 'Enter valid amount';
                                }
                                return null;
                              },
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: TextFormField(
                              controller: _advanceCtrl,
                              enabled: !isPrGift,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText:
                                    'Client Payments Received (${AgencyConfig.currencySymbol})',
                              ),
                              validator: (v) {
                                if (isPrGift) return null;
                                final val = double.tryParse(v ?? '');
                                if (val == null || val < 0) {
                                  return 'Enter valid amount';
                                }
                                if (val < minAdvance) {
                                  return 'Min ${AppFormatters.inr(minAdvance)} (creator advances paid)';
                                }
                                final maxBudget = _previewEffectiveBudget();
                                if (val > maxBudget + 0.01) {
                                  return 'Exceeds effective budget (${AppFormatters.inr(maxBudget)})';
                                }
                                return null;
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _gmvBudgetCtrl,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText:
                                    'Barter / Product GMV (${AgencyConfig.currencySymbol})',
                              ),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: InkWell(
                              onTap: _pickDeadline,
                              child: InputDecorator(
                                decoration: const InputDecoration(
                                  labelText: 'Target Deadline',
                                  suffixIcon: Icon(
                                    Icons.calendar_today_outlined,
                                    size: 16,
                                  ),
                                ),
                                child: Text(
                                  AppFormatters.mediumDate.format(_deadline),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      SwitchListTile(
                        title: Text(
                          '${AgencyConfig.taxLabel} Exclusive Pricing ($taxPct%)',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        value: !isPrGift && _isGstExclusive,
                        activeThumbColor: AppTheme.primaryPurple,
                        contentPadding: EdgeInsets.zero,
                        onChanged: isPrGift
                            ? null
                            : (v) => setState(() => _isGstExclusive = v),
                      ),
                    ],
                  ),
                ),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: _isSaving
                          ? null
                          : () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 12),
                    ElevatedButton(
                      onPressed: _isSaving ? null : _save,
                      child: _isSaving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text('Save Changes'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
