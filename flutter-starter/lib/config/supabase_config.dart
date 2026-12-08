import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Cấu hình Supabase cho FamCare.
///
/// Đọc từ file `.env` ở thư mục gốc của project Flutter:
/// ```env
/// SUPABASE_URL=https://xxxx.supabase.co
/// SUPABASE_ANON_KEY=eyJ...
/// ```
///
/// Không ghi key thật vào code, không commit file `.env` lên Git.
/// Lấy 2 giá trị này trong Supabase Dashboard > Project Settings > API.
class SupabaseConfig {
  static String get url {
    final value = dotenv.env['SUPABASE_URL'] ?? '';
    if (value.isEmpty) {
      throw StateError(
        'Thiếu SUPABASE_URL trong file .env. '
        'Xem README.md ở thư mục flutter-starter.',
      );
    }
    return value;
  }

  static String get anonKey {
    final value = dotenv.env['SUPABASE_ANON_KEY'] ?? '';
    if (value.isEmpty) {
      throw StateError(
        'Thiếu SUPABASE_ANON_KEY trong file .env. '
        'Xem README.md ở thư mục flutter-starter.',
      );
    }
    return value;
  }
}
