String humanLoginError(Object error) {
  final msg = error.toString();
  if (msg.contains('invalid_otp')) {
    return 'Kode OTP salah atau telah kedaluwarsa.';
  }
  if (msg.contains('invalid_email')) {
    return 'Format email tidak valid atau menggunakan domain sementara.';
  }
  if (msg.contains('SocketException') || msg.contains('TimeoutException')) {
    return 'Belum dapat terhubung ke server. Periksa jaringan Anda.';
  }
  return 'Gagal masuk. Silakan coba lagi.';
}
