import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/premium.dart';
import '../../../core/config/app_config.dart';
import '../../../core/errors/app_exception.dart';
import 'application_providers.dart';

class RegisterWizardScreen extends ConsumerStatefulWidget {
  const RegisterWizardScreen({super.key});

  @override
  ConsumerState<RegisterWizardScreen> createState() =>
      _RegisterWizardScreenState();
}

class _RegisterWizardScreenState extends ConsumerState<RegisterWizardScreen> {
  final _accountFormKey = GlobalKey<FormState>();
  final _vehicleFormKey = GlobalKey<FormState>();

  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  final _modelCtrl = TextEditingController();
  final _yearCtrl = TextEditingController();
  final _plateCtrl = TextEditingController();
  final _colorCtrl = TextEditingController();

  bool _hidden = true;
  int _step = 0;
  String _selectedPlanId = AppConfig.plans[1].id;
  final List<XFile> _carPhotos = [];
  final _picker = ImagePicker();

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _modelCtrl.dispose();
    _yearCtrl.dispose();
    _plateCtrl.dispose();
    _colorCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickPhotos() async {
    final remaining = 4 - _carPhotos.length;
    if (remaining <= 0) return;
    final picked = await _picker.pickMultiImage(imageQuality: 80);
    if (!mounted || picked.isEmpty) return;
    setState(() {
      _carPhotos.addAll(picked.take(remaining));
    });
  }

  void _nextStep() {
    if (_step == 0 && !_accountFormKey.currentState!.validate()) return;
    if (_step == 1 && !_vehicleFormKey.currentState!.validate()) return;
    if (_step < 2) {
      setState(() => _step += 1);
    }
  }

  Future<void> _submit() async {
    final ok = await ref
        .read(applicationControllerProvider.notifier)
        .register(
          name: _nameCtrl.text,
          phone: _phoneCtrl.text,
          email: _emailCtrl.text,
          password: _passwordCtrl.text,
          model: _modelCtrl.text,
          year: int.parse(_yearCtrl.text.trim()),
          plate: _plateCtrl.text,
          color: _colorCtrl.text,
          planId: _selectedPlanId,
          carPhotos: _carPhotos,
        );

    if (ok && mounted) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(applicationControllerProvider);
    final isLoading = state.isLoading;
    final theme = Theme.of(context);

    void back() {
      if (_step > 0) {
        setState(() => _step--);
      } else {
        Navigator.of(context).maybePop();
      }
    }

    return PopScope(
      canPop: _step == 0 && !isLoading,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && !isLoading && _step > 0) back();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: BackButton(onPressed: isLoading ? () {} : back),
          title: const Text('Apply for insurance'),
        ),
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 580),
              child: SingleChildScrollView(
                key: ValueKey(_step),
                child: Column(
                  children: [
                    const Skyline(),
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ProgressSteps(_step),
                          const SizedBox(height: 18),
                          Text(
                            [
                              'Personal details',
                              'Vehicle details',
                              'Choose your plan',
                            ][_step],
                            style: theme.textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 20),
                          if (_step == 0) _buildAccountStep(),
                          if (_step == 1) _buildVehicleStep(),
                          if (_step == 2) _buildPlanStep(theme),
                          if (state.hasError) ...[
                            const SizedBox(height: 16),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.errorContainer,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                mapErrorToMessage(state.error!),
                                style: TextStyle(
                                  color: theme.colorScheme.onErrorContainer,
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 20),
                          LayoutBuilder(
                            builder: (context, box) {
                              final primary = PrimaryAction(
                                _step < 2 ? 'Continue' : 'Submit application',
                                busy: isLoading,
                                onTap: _step < 2
                                    ? () async {
                                        FocusScope.of(context).unfocus();
                                        _nextStep();
                                      }
                                    : _submit,
                              );
                              if (_step == 0) return primary;
                              final previous = OutlinedButton(
                                onPressed: isLoading ? null : back,
                                child: const Text('Back'),
                              );
                              return box.maxWidth <
                                      MediaQuery.textScalerOf(context)
                                          .scale(300)
                                  ? Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        primary,
                                        const SizedBox(height: 10),
                                        previous,
                                      ],
                                    )
                                  : Row(
                                      children: [
                                        Expanded(flex: 2, child: previous),
                                        const SizedBox(width: 12),
                                        Expanded(flex: 4, child: primary),
                                      ],
                                    );
                            },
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
      ),
    );
  }

  Widget _buildAccountStep() {
    return Form(
      key: _accountFormKey,
      child: Column(
        children: [
          TextFormField(
            controller: _nameCtrl,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Full Name',
              prefixIcon: Icon(Icons.person_outline),
            ),
            validator: (v) =>
                (v == null || v.trim().length < 2) ? 'Enter your name' : null,
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _phoneCtrl,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Phone Number',
              prefixIcon: Icon(Icons.phone_outlined),
            ),
            validator: (v) => (v == null || v.trim().length < 8)
                ? 'Enter a valid phone number'
                : null,
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _emailCtrl,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Email Address',
              prefixIcon: Icon(Icons.email_outlined),
            ),
            validator: (v) =>
                (v == null || !v.contains('@')) ? 'Enter a valid email' : null,
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _passwordCtrl,
            obscureText: _hidden,
            decoration: InputDecoration(
              labelText: 'Password',
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(
                tooltip: _hidden ? 'Show password' : 'Hide password',
                onPressed: () => setState(() => _hidden = !_hidden),
                icon: Icon(
                  _hidden
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
              ),
            ),
            validator: (v) =>
                (v == null || v.length < 6) ? 'Minimum 6 characters' : null,
          ),
        ],
      ),
    );
  }

  Widget _buildVehicleStep() {
    return Form(
      key: _vehicleFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _modelCtrl,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Vehicle model',
              prefixIcon: Icon(Icons.directions_car_outlined),
            ),
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Enter vehicle model' : null,
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _yearCtrl,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Year',
              prefixIcon: Icon(Icons.calendar_today_outlined),
            ),
            validator: (v) {
              final year = int.tryParse(v?.trim() ?? '');
              if (year == null || year < 1950 || year > 2030) {
                return 'Enter a valid year';
              }
              return null;
            },
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _plateCtrl,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'License Plate',
              prefixIcon: Icon(Icons.badge_outlined),
            ),
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Enter plate number' : null,
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _colorCtrl,
            decoration: const InputDecoration(
              labelText: 'Color',
              prefixIcon: Icon(Icons.palette_outlined),
            ),
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Enter vehicle color' : null,
          ),
          const SizedBox(height: 18),
          PhotoPicker(
            title: 'Car photos (optional)',
            photos: _carPhotos,
            add: _pickPhotos,
            remove: (i) => setState(() => _carPhotos.removeAt(i)),
          ),
        ],
      ),
    );
  }

  Widget _buildPlanStep(ThemeData theme) {
    return Column(
      children: AppConfig.plans.map((plan) {
        final selected = _selectedPlanId == plan.id;
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Semantics(
            selected: selected,
            button: true,
            child: Card(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(
                  color: selected
                      ? theme.colorScheme.primary
                      : theme.colorScheme.outlineVariant,
                  width: selected ? 2 : 1,
                ),
              ),
              color: selected
                  ? theme.colorScheme.primaryContainer.withValues(alpha: 0.45)
                  : null,
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => setState(() => _selectedPlanId = plan.id),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            selected
                                ? Icons.check_circle
                                : Icons.radio_button_off,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  plan.name,
                                  style: theme.textTheme.titleLarge,
                                ),
                                Text(
                                  price(plan.priceEgp),
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    color: theme.colorScheme.primary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            plan.id == 'premium'
                                ? Icons.diamond_outlined
                                : Icons.shield_outlined,
                            size: 32,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(plan.summary),
                      const SizedBox(height: 8),
                      ...plan.highlights.map(
                        (h) => Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Row(
                            children: [
                              Icon(
                                Icons.check_circle_outline,
                                size: 16,
                                color: theme.colorScheme.primary,
                              ),
                              const SizedBox(width: 6),
                              Expanded(child: Text(h)),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}
