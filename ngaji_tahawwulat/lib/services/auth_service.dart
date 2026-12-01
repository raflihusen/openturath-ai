import 'dart:async';
import '../models/user_model.dart';
import 'maktabah_api_service.dart';

bool isExclusiveAccount(UserModel? user) => user?.isVip == true;

class AuthService {
  static final AuthService _instance = AuthService._internal();
  factory AuthService() => _instance;
  AuthService._internal();

  final MaktabahApiService _api = MaktabahApiService.instance;
  UserModel? _cachedUser;

  UserModel? get cachedCurrentUser {
    final u = _api.currentUserNotifier.value;
    if (u != null) {
      _cachedUser = _fromSession(u);
    }
    return _cachedUser;
  }

  Stream<UserModel?> get userStream async* {
    final initial = await restoreUser();
    yield initial;
    final controller = StreamController<UserModel?>();
    void listener() {
      final u = _api.currentUserNotifier.value;
      final mapped = u == null ? null : _fromSession(u);
      _cachedUser = mapped;
      if (!controller.isClosed) controller.add(mapped);
    }

    _api.currentUserNotifier.addListener(listener);
    yield* controller.stream;
  }

  UserModel _fromSession(MaktabahSessionUser u) => UserModel(
        uid: 'maktabah_${u.email}',
        name: u.name,
        email: u.email,
        ownedBookIds: u.ownedBookIds,
        isVip: u.isVip || UserModel.isVipEmail(u.email),
        plan: u.isVip ? 'vip' : (u.ownedBookIds.isNotEmpty ? 'permanent' : 'reader'),
      );

  Future<UserModel?> restoreUser() async {
    final s = await _api.restoreCachedUser();
    if (s == null) return null;
    _cachedUser = _fromSession(s);
    return _cachedUser;
  }

  Future<UserModel?> refreshFromServer() async {
    final s = await _api.refreshMe();
    if (s == null) return null;
    _cachedUser = _fromSession(s);
    return _cachedUser;
  }

  Future<void> signOut() async {
    _cachedUser = null;
    await _api.logout();
  }
}
