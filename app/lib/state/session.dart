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

  /// Shortest time the splash stays up (app start and after login), so it
  /// doesn't just flash. Screenshot/test harnesses can set it to zero.
  static Duration splashMin = const Duration(milliseconds: 1500);

  /// Customer tapped "Skip" on the login screen: browse prices and count
  /// clothes without an account. Login + address are asked at booking.
  bool guest = false;
  AppUser? user;
  List<Address> addresses = [];
  Address? selectedAddress;
  VendorProfile? vendor;

  DemoControls? get demo => api is DemoControls ? api as DemoControls : null;

  AppStage get stage {
    final u = user;
    if (_loading) return AppStage.loading;
    if (u == null) return guest ? AppStage.customerHome : AppStage.signedOut;
    switch (u.role) {
      case null:
        return AppStage.chooseRole;
      case UserRole.customer:
        // Name and address are asked when the customer books, not up front.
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
    final minSplash = Future<void>.delayed(splashMin);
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
    await minSplash;
    _loading = false;
    notifyListeners();
  }

  /// [asRole] is what the login screen was opened for (customer by default,
  /// laundry from the "Partner sign-in" link). It is only used for new
  /// numbers; a number that already has a role keeps it.
  /// [showSplash] false keeps the current screen (login in the middle of
  /// booking); otherwise the splash shows while the account loads.
  Future<void> signedIn(AuthResult r,
      {UserRole asRole = UserRole.customer, bool showSplash = true}) async {
    final minSplash = showSplash ? Future<void>.delayed(splashMin) : Future<void>.value();
    if (showSplash) {
      _loading = true;
      notifyListeners();
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, r.token);
    user = r.user;
    if (user!.role == null) {
      try {
        user = await api.setRole(asRole);
      } catch (_) {
        // Falls back to the role question screen.
      }
    }
    try {
      await _loadRoleData();
    } finally {
      await minSplash;
      _loading = false;
      notifyListeners();
    }
  }

  /// "Skip" on the login screen.
  void continueAsGuest() {
    guest = true;
    notifyListeners();
  }

  bool get isGuest => user == null;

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

  Future<Address> updateAddress(Address a) async {
    final saved = await api.updateAddress(a);
    addresses = await api.getAddresses();
    if (selectedAddress?.id == saved.id) selectedAddress = saved;
    notifyListeners();
    return saved;
  }

  Future<void> deleteAddress(String id) async {
    await api.deleteAddress(id);
    addresses = await api.getAddresses();
    if (selectedAddress?.id == id) {
      selectedAddress = addresses.isEmpty ? null : addresses.first;
    }
    notifyListeners();
  }

  /// Deletes the account on the server, then clears this phone.
  Future<void> deleteAccount() async {
    await api.deleteAccount();
    await logout();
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
    guest = false;
    vendor = null;
    addresses = [];
    selectedAddress = null;
    notifyListeners();
  }
}
