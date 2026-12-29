import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'physics_catalog.dart';
import 'physics_page.dart';
import 'physics_newton_rings_models.dart';
import 'physics_newton_rings_page.dart';
import 'physics_electron_charge_models.dart';
import 'physics_electron_charge_page.dart';
import 'physics_galvanometer_models.dart';
import 'physics_galvanometer_page.dart';
import 'physics_electrostatic_field_models.dart';
import 'physics_electrostatic_field_page.dart';
import 'physics_voltage_current_models.dart';
import 'physics_voltage_current_page.dart';
import 'physics_youngs_modulus_models.dart';
import 'physics_youngs_modulus_page.dart';
import 'physics_potential_difference_models.dart';
import 'physics_potential_difference_page.dart';
import 'physics_sound_speed_models.dart';
import 'physics_sound_speed_page.dart';
import 'physics_liquid_refraction_models.dart';
import 'physics_liquid_refraction_page.dart';
import 'physics_solid_density_models.dart';
import 'physics_solid_density_page.dart';
import 'physics_single_arm_bridge_models.dart';
import 'physics_single_arm_bridge_page.dart';
import 'physics_hall_effect_models.dart';
import 'physics_hall_effect_page.dart';
import 'physics_franck_hertz_models.dart';
import 'physics_franck_hertz_page.dart';
import 'physics_photoelectric_planck_models.dart';
import 'physics_photoelectric_planck_page.dart';
import 'physics_millikan_oil_drop_models.dart';
import 'physics_millikan_oil_drop_page.dart';
import 'physics_metal_work_function_models.dart';
import 'physics_metal_work_function_page.dart';
import 'physics_rigid_rotation_models.dart';
import 'physics_rigid_rotation_page.dart';
import 'physics_ohmmeter_models.dart';
import 'physics_ohmmeter_page.dart';
import 'physics_enamel_wire_resistivity_models.dart';
import 'physics_enamel_wire_resistivity_page.dart';
import 'physics_rheostat_characteristic_models.dart';
import 'physics_rheostat_characteristic_page.dart';

class LocalPhysics extends StatefulWidget {
  const LocalPhysics({super.key, required this.onBack, required this.index});
  final VoidCallback onBack;
  final int index;
  @override
  State<LocalPhysics> createState() => LocalPhysicsState();
}

class LocalPhysicsState extends State<LocalPhysics> {
  PhysicsCalculatorDefinition? _active;
  bool _catalog = false;
  void back() {
    if (_active != null) {
      setState(() => _active = null);
    } else if (_catalog) {
      setState(() => _catalog = false);
    } else {
      widget.onBack();
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected = _active;
    return Stack(
      fit: StackFit.expand,
      children: [
        Offstage(
          offstage: selected != null,
          child: TickerMode(
            enabled: selected == null,
            child: PhysicsPage(
              onBack: widget.onBack,
              initialCatalogOpen: _catalog,
              selectedCalculatorId: selected?.id,
              onNavigationChanged: (open) => setState(() => _catalog = open),
              onOpenCalculator: (item) => setState(() => _active = item),
            ),
          ),
        ),
        if (selected != null) _calculator(selected.id),
      ],
    );
  }

  Widget _calculator(String id) {
    final key = 'huazhu.local.physics.${widget.index}.$id';
    Future<T?> read<T>(T Function(Object?) parse) async {
      final raw = (await SharedPreferences.getInstance()).getString(key);
      if (raw == null) return null;
      return parse(jsonDecode(raw));
    }

    Future<void> save(Object? inputs) async {
      final saved = await (await SharedPreferences.getInstance()).setString(
        key,
        jsonEncode(inputs),
      );
      if (!saved) throw StateError('保存失败');
    }

    switch (id) {
      case 'newton-rings':
        return PhysicsNewtonRingsPage(
          onBack: back,
          loadSaved: () => read(NewtonRingsState.fromJson),
          save: (state, calculation) => save(state.toJson()),
        );
      case 'electron-charge':
        return PhysicsElectronChargePage(
          onBack: back,
          loadSaved: () => read(ElectronChargeState.fromJson),
          save: (state, calculation) => save(state.toJson()),
        );
      case 'galvanometer':
        return PhysicsGalvanometerPage(
          onBack: back,
          loadSaved: () => read(GalvanometerState.fromJson),
          save: (state, calculation) => save(state.toJson()),
        );
      case 'electrostatic-field':
        return PhysicsElectrostaticFieldPage(
          onBack: back,
          loadSaved: () => read(ElectrostaticFieldState.fromJson),
          save: (state, calculation) => save(state.toJson()),
        );
      case 'voltage-current':
        return PhysicsVoltageCurrentPage(
          onBack: back,
          loadSaved: () => read(VoltageCurrentState.fromJson),
          save: (state, calculation) => save(state.toJson()),
        );
      case 'youngs-modulus':
        return PhysicsYoungsModulusPage(
          onBack: back,
          loadSaved: () => read(YoungsModulusState.fromJson),
          save: (state, calculation) => save(state.toJson()),
        );
      case 'potential-difference':
        return PhysicsPotentialDifferencePage(
          onBack: back,
          loadSaved: () => read(PotentialDifferenceState.fromJson),
          save: (state, calculation) => save(state.toJson()),
        );
      case 'sound-speed':
        return PhysicsSoundSpeedPage(
          onBack: back,
          loadSaved: () => read(SoundSpeedState.fromJson),
          save: (state, calculation) => save(state.toJson()),
        );
      case 'liquid-refractive-index':
        return PhysicsLiquidRefractionPage(
          onBack: back,
          loadSaved: () => read(LiquidRefractionState.fromJson),
          save: (state, calculation) => save(state.toJson()),
        );
      case 'solid-density':
        return PhysicsSolidDensityPage(
          onBack: back,
          loadSaved: () => read(SolidDensityState.fromJson),
          save: (state, calculation) => save(state.toJson()),
        );
      case 'single-arm-bridge':
        return PhysicsSingleArmBridgePage(
          onBack: back,
          loadSaved: () => read(SingleArmBridgeState.fromJson),
          save: (state, calculation) => save(state.toJson()),
        );
      case 'hall-effect':
        return PhysicsHallEffectPage(
          onBack: back,
          loadSaved: () => read(HallEffectState.fromJson),
          save: (state, calculation) => save(state.toJson()),
        );
      case 'franck-hertz':
        return PhysicsFranckHertzPage(
          onBack: back,
          loadSaved: () => read(FranckHertzState.fromJson),
          save: (state, calculation) => save(state.toJson()),
        );
      case 'photoelectric-planck':
        return PhysicsPhotoelectricPlanckPage(
          onBack: back,
          loadSaved: () => read(PhotoelectricPlanckState.fromJson),
          save: (state, calculation) => save(state.toJson()),
        );
      case 'millikan-oil-drop':
        return PhysicsMillikanOilDropPage(
          onBack: back,
          loadSaved: () => read(MillikanState.fromJson),
          save: (state, calculation) => save(state.toJson()),
        );
      case 'metal-work-function':
        return PhysicsMetalWorkFunctionPage(
          onBack: back,
          loadSaved: () => read(MetalWorkState.fromJson),
          save: (state, calculation) => save(state.toJson()),
        );
      case 'rigid-rotation':
        return PhysicsRigidRotationPage(
          onBack: back,
          loadSaved: () => read(RigidRotationState.fromJson),
          save: (state, calculation) => save(state.toJson()),
        );
      case 'ohmmeter':
        return PhysicsOhmmeterPage(
          onBack: back,
          loadSaved: () => read(OhmmeterState.fromJson),
          save: (state, calculation) => save(state.toJson()),
        );
      case 'enamel-wire-resistivity':
        return PhysicsEnamelWireResistivityPage(
          onBack: back,
          loadSaved: () => read(EnamelWireResistivityState.fromJson),
          save: (state, calculation) => save(state.toJson()),
        );
      case 'rheostat-characteristic':
        return PhysicsRheostatCharacteristicPage(
          onBack: back,
          loadSaved: () => read(RheostatState.fromJson),
          save: (state, calculation) => save(state.toJson()),
        );
      default:
        throw ArgumentError.value(id);
    }
  }
}
