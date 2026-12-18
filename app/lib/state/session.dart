import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/api.dart';
import '../data/payment.dart';
import '../models/address.dart';
import '../models/user.dart';
import '../models/vendor.dart';

enum AppStage {
  loading,
  signedOut,
  chooseRole,
  customerProfile,
  customerAddress,
  customerHome,
  vendorOnboarding,
  vendorPending,
  vendorHome,
}

/// Who is signed in and which part of the app they see.
/// The root widget rebuilds on every change and shows the right flow.
class Session extends ChangeNotifier {
  Session({required this.api, required this.payments});

  final SwoopdryApi api;
  final PaymentGateway payments;

  static const _tokenKey = 'sd_token';

  bool _loading = true;
  AppUser? user;
  List<Address> addresses = [];
  Address? selectedAddress;
  VendorProfile? vendor;

  DemoControls? get demo => api is DemoControls ? api as DemoControls : null;

  AppStage get stage {
    final u = user;
    if (_loading) return AppStage.loading;
    if (u == null) return AppStage.signedOut;
    switch (u.role) {
      case null:
        return AppStage.chooseRole;
      case UserRole.customer:
        if (!u.hasProfile) return AppStage.customerProfile;
        if (addresses.isEmpty) return AppStage.customerAddress;
        return AppStage.customerHome;
      case UserRole.laundry:
        final v = vendor;
        if (v == null || v.status == VendorStatus.draft) {
          return AppStage.vendorOnboarding;
        }
        if (v.status == VendorStatus.approved) return AppStage.vendorHome;
        return AppStage.vendorPending;
    }
  }

  /// Splash: restore a saved login.
  Future<void> restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final t = prefs.getString(_tokenKey);
      if (t != null) {
        api.token = t;
        user = await api.me();
        if (user == null) {
          await prefs.remove(_tokenKey);
        } else {
          await _loadRoleData();
        }
      }
    } catch (_) {
      user = null;
    }
    _loading = false;
    notifyListeners();
  }

  Future<void> signedIn(AuthResult r) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, r.token);
    user = r.user;
    await _loadRoleData();
    notifyListeners();
  }

  Future<void> _loadRoleData() async {
    final u = user;
    if (u == null) return;
    if (u.role == UserRole.customer) {
      addresses = await api.getAddresses();
      selectedAddress = addresses.isEmpty ? null : addresses.first;
    } else if (u.role == UserRole.laundry) {
      vendor = await api.getVendorProfile();
    }
  }

  Future<void> chooseRole(UserRole role) async {
    user = await api.setRole(role);
    await _loadRoleData();
    notifyListeners();
  }

  Future<void> saveProfile({
    required String name,
    String? email,
    String? referralCode,
  }) async {
    user = await api.updateProfile(
        name: name, email: email, referralCode: referralCode);
    notifyListeners();
  }

  Future<void> setNotifications({bool? whatsapp, bool? push}) async {
    final u = user!;
    user = await api.updateProfile(
        name: u.name ?? '', email: u.email, whatsappUpdates: whatsapp, pushUpdates: push);
    notifyListeners();
  }

  Future<Address> addAddress(Address a) async {
    final saved = await api.saveAddress(a);
    addresses = await api.getAddresses();
    selectedAddress = saved;
    notifyListeners();
    return saved;
  }

  void selectAddress(Address a) {
    selectedAddress = a;
    notifyListeners();
  }

  /// After an order (ordersPlaced changes) or wallet change.
  Future<void> refreshUser() async {
    user = await api.me() ?? user;
    notifyListeners();
  }

  void setVendor(VendorProfile v) {
    vendor = v;
    notifyListeners();
  }

  Future<void> refreshVendor() async {
    vendor = await api.getVendorProfile();
    notifyListeners();
  }

  Future<void> logout() async {
    try {
      await api.logout();
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    user = null;
    vendor = null;
    addresses = [];
    selectedAddress = null;
    notifyListeners();
  }
}
