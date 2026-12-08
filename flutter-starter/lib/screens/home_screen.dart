import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Màn hình Home tuần 1 của FamCare.
///
/// Tuần 1 chỉ làm 3 việc:
///   1. Đăng nhập / đăng ký bằng email (Supabase Auth).
///   2. Đọc danh sách gia đình của user từ bảng `families`.
///   3. Tạo 1 gia đình mẫu để test insert/select + RLS.
///
/// Nút "Tải lên kết quả xét nghiệm" chỉ là placeholder, bấm vào sẽ báo
/// "Tuần 2" — luồng upload PDF + Gemini làm ở tuần 2.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _familyNameController = TextEditingController();

  List<Map<String, dynamic>> _families = [];
  bool _loading = false;
  String? _message;

  SupabaseClient get _client => Supabase.instance.client;

  bool get _isSignedIn => _client.auth.currentUser != null;

  @override
  void initState() {
    super.initState();
    _client.auth.onAuthStateChange.listen((_) {
      if (mounted) setState(() {});
    });
    _loadFamilies();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _familyNameController.dispose();
    super.dispose();
  }

  Future<void> _loadFamilies() async {
    if (!_isSignedIn) return;
    setState(() => _loading = true);
    try {
      final rows = await _client
          .from('families')
          .select('id, name, created_at')
          .order('created_at');
      setState(() {
        _families = List<Map<String, dynamic>>.from(rows);
        _message = null;
      });
    } catch (e) {
      setState(() => _message = 'Không tải được danh sách gia đình: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _signUp() async {
    await _authAction(
      () => _client.auth.signUp(
        email: _emailController.text.trim(),
        password: _passwordController.text.trim(),
      ),
      'Đã gửi email xác nhận (nếu bật Confirm email). Kiểm tra hộp thư rồi đăng nhập lại.',
    );
  }

  Future<void> _signIn() async {
    await _authAction(
      () => _client.auth.signInWithPassword(
        email: _emailController.text.trim(),
        password: _passwordController.text.trim(),
      ),
      'Đã đăng nhập.',
    );
    await _loadFamilies();
  }

  Future<void> _authAction(
    Future<void> Function() action,
    String successMessage,
  ) async {
    setState(() => _message = null);
    try {
      await action();
      setState(() => _message = successMessage);
    } on AuthException catch (e) {
      setState(() => _message = 'Lỗi đăng nhập/đăng ký: ${e.message}');
    } catch (e) {
      setState(() => _message = 'Lỗi: $e');
    }
  }

  Future<void> _createSampleFamily() async {
    final user = _client.auth.currentUser;
    if (user == null) return;
    final name = _familyNameController.text.trim().isEmpty
        ? 'Gia đình mẫu'
        : _familyNameController.text.trim();
    try {
      final family = await _client
          .from('families')
          .insert({'name': name, 'created_by': user.id})
          .select()
          .single();
      await _client.from('family_members').insert({
        'family_id': family['id'],
        'user_id': user.id,
        'name': 'Tôi',
        'relationship': 'self',
        'is_patient': false,
      });
      setState(() => _message = 'Đã tạo gia đình "$name".');
      await _loadFamilies();
    } catch (e) {
      setState(() => _message = 'Không tạo được gia đình: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = _client.auth.currentUser;
    return Scaffold(
      appBar: AppBar(
        title: const Text('FamCare — Sổ Sức Khỏe Gia Đình'),
        actions: [
          if (_isSignedIn)
            IconButton(
              icon: const Icon(Icons.logout),
              tooltip: 'Đăng xuất',
              onPressed: () async {
                await _client.auth.signOut();
                setState(() => _families = []);
              },
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!_isSignedIn) ...[
              const Text(
                'Đăng nhập bằng email để bắt đầu.',
                style: TextStyle(fontSize: 16),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Email',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _passwordController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Mật khẩu (từ 8 ký tự)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      onPressed: _signIn,
                      child: const Text('Đăng nhập'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _signUp,
                      child: const Text('Đăng ký'),
                    ),
                  ),
                ],
              ),
            ] else ...[
              Text(
                'Đã đăng nhập: ${user?.email ?? ''}',
                style: const TextStyle(fontSize: 16),
              ),
              const SizedBox(height: 16),
              const Text(
                'Gia đình của tôi',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              if (_loading)
                const Center(child: CircularProgressIndicator())
              else if (_families.isEmpty)
                const Text('Chưa có gia đình nào. Tạo gia đình mẫu bên dưới để test.')
              else
                for (final family in _families)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.family_restroom),
                      title: Text(family['name'] as String? ?? ''),
                      subtitle: Text('ID: ${family['id']}'),
                    ),
                  ),
              const SizedBox(height: 16),
              TextField(
                controller: _familyNameController,
                decoration: const InputDecoration(
                  labelText: 'Tên gia đình mẫu',
                  hintText: 'Ví dụ: Gia đình Nguyễn',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _createSampleFamily,
                icon: const Icon(Icons.add),
                label: const Text('Tạo gia đình mẫu (test tuần 1)'),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Upload PDF + AI trích xuất chỉ số làm ở Tuần 2.',
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.upload_file),
                label: const Text('Tải lên kết quả xét nghiệm (Tuần 2)'),
              ),
            ],
            if (_message != null) ...[
              const SizedBox(height: 16),
              Text(_message!, style: const TextStyle(color: Colors.teal)),
            ],
          ],
        ),
      ),
    );
  }
}
