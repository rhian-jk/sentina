import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/equipment.dart';
import 'dashboard_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final SupabaseClient _db = Supabase.instance.client;

  bool _isSignUp = false;
  bool _obscureAuth = true;
  bool _isSubmitting = false;

  String _selectedRole = 'Student';
  String _selectedLab = 'Medical Lab';
  String _selectedFacultyDepartment = 'Medical Sciences Department';

  final _fullNameController = TextEditingController();
  final _userIdController = TextEditingController();
  final _emailController = TextEditingController();
  final _departmentController = TextEditingController();
  final _passwordController = TextEditingController();
  final _pinController = TextEditingController();

  String? _errorText;

  static const List<String> _roles = [
    'Student',
    'Faculty',
    'Lab Technician',
  ];

  static const List<String> _labs = [
    'Medical Lab',
    'Computer Lab',
    'Culinary Lab',
  ];

  static const List<String> _facultyDepartments = [
    'Medical Sciences Department',
    'Computing & Information Sciences',
    'Hospitality & Culinary Arts',
    'General Sciences',
  ];

  bool get _usesPin =>
      _selectedRole == 'Faculty' || _selectedRole == 'Lab Technician';

  String _idLabelForRole(String role) {
    switch (role) {
      case 'Faculty':
        return 'Faculty ID';
      case 'Lab Technician':
        return 'Lab Technician ID';
      default:
        return 'Student ID';
    }
  }

  static const Map<String, List<String>> _labProgramKeywords = {
    'Medical Lab': [
      'med',
      'nursing',
      'bsn',
      'sn',
      'pharma',
      'pharmacy',
      'bsph',
      'medtech',
      'medical technology',
      'bsmt',
      'bio',
      'biology',
      'bsbio',
      'pt',
      'physical therapy',
      'ot',
      'occupational therapy',
      'radtech',
      'radiologic',
      'dentistry',
      'dmd',
      'midwifery',
      'psych',
      'psychology',
      'public health',
      'nutrition',
      'dietetics',
      'health',
      'clinical',
      'rt',
      'mt',
      'ph',
    ],
    'Computer Lab': [
      'cs',
      'bscs',
      'computer science',
      'it',
      'bsit',
      'information technology',
      'is',
      'bsis',
      'information systems',
      'cpe',
      'bscpe',
      'computer engineering',
      'mma',
      'bma',
      'multimedia',
      'emc',
      'game',
      'data science',
      'cyber',
      'software',
      'computing',
      'ict',
      'act',
      'lis',
    ],
    'Culinary Lab': [
      'culinary',
      'hm',
      'bshm',
      'hospitality',
      'hrm',
      'bshrm',
      'tm',
      'bstm',
      'tourism',
      'fb',
      'food',
      'baking',
      'pastry',
      'chef',
      'kitchen',
      'hotel',
      'restaurant',
      'cruiseline',
      'cako',
      'catering',
    ],
  };

  bool _isCourseAlignedWithLab(String courseAndSection, String lab) {
    final normalized = courseAndSection.toLowerCase().trim();
    if (normalized.isEmpty) return false;

    final keywords = _labProgramKeywords[lab] ?? [];
    for (final kw in keywords) {
      final pattern = RegExp('(^|[^a-z])${RegExp.escape(kw)}([^a-z]|\$)');
      if (pattern.hasMatch(normalized)) {
        return true;
      }
    }
    return false;
  }

  bool _isFacultyDeptAlignedWithLab(String department, String lab) {
    if (department == 'General Sciences') return true;
    const mapping = {
      'Medical Sciences Department': 'Medical Lab',
      'Computing & Information Sciences': 'Computer Lab',
      'Hospitality & Culinary Arts': 'Culinary Lab',
    };
    return mapping[department] == lab;
  }

  AppUser _appUserFromDbRow(Map<String, dynamic> row) {
    final labId = row['lab_id'] as int?;
    final labName = (row['lab_name'] as String?)?.trim() ??
        labNameById[labId] ??
        'Medical Lab';
    return AppUser(
      userId: ((row['user_code'] ?? row['user_id'] ?? row['id'] ?? '')
              .toString())
          .trim(),
      fullName: ((row['full_name'] ?? '').toString()).trim(),
      email: ((row['email'] ?? '').toString()).trim(),
      password: row['password'] as String?,
      role: ((row['role'] ?? 'Student').toString()).trim(),
      labName: labName,
      department: row['department'] as String?,
      securityPin: row['security_pin'] as String?,
    );
  }

  Future<void> _syncUsersFromSupabase() async {
    try {
      await syncLabsAndEquipmentFromSupabase(_db);
      final rows = await _db.from('users').select('*');
      if (rows is List) {
        final fetched = <AppUser>[];
        for (final r in rows) {
          if (r is Map<String, dynamic>) {
            final u = _appUserFromDbRow(r);
            if (u.email.isNotEmpty || u.userId.isNotEmpty) {
              fetched.add(u);
            }
          }
        }
        if (fetched.isNotEmpty && mounted) {
          setState(() {
            registeredUsers
              ..clear()
              ..addAll(fetched);
          });
        }
      }
    } catch (_) {
      // Keep local cache if offline or RLS restricts reading users
    }
  }

  @override
  void initState() {
    super.initState();
    _syncUsersFromSupabase();
  }

  void _applyAutofillSuggestion(AppUser account) {
    setState(() {
      _isSignUp = false;
      _selectedRole = account.role;
      _selectedLab = account.labName;
      _emailController.text = account.email;
      _passwordController.clear();
      _pinController.clear();
      _errorText = null;
    });
  }

  void _clearFields() {
    _fullNameController.clear();
    _userIdController.clear();
    _emailController.clear();
    _departmentController.clear();
    _passwordController.clear();
    _pinController.clear();
    _errorText = null;
  }

  Future<void> _submitSignUp() async {
    if (_isSubmitting) return;

    final fullName = _fullNameController.text.trim();
    final userId = _userIdController.text.trim();
    final email = _emailController.text.trim();
    final dept = _selectedRole == 'Faculty'
        ? _selectedFacultyDepartment
        : (_selectedRole == 'Student' ? _departmentController.text.trim() : null);
    final password = _passwordController.text.trim();
    final pin = _pinController.text.trim();

    if (fullName.isEmpty || userId.isEmpty || email.isEmpty) {
      setState(() => _errorText = 'Please fill in all required fields.');
      return;
    }

    if (!email.contains('@')) {
      setState(() => _errorText = 'Please enter a valid email address.');
      return;
    }

    if (_selectedRole == 'Student') {
      if (dept == null || dept.isEmpty) {
        setState(() => _errorText = 'Please enter your Course & Section.');
        return;
      }
      if (!_isCourseAlignedWithLab(dept, _selectedLab)) {
        setState(() => _errorText =
            'Your Course & Section ("$dept") does not align with $_selectedLab.');
        return;
      }
    } else if (_selectedRole == 'Faculty') {
      if (!_isFacultyDeptAlignedWithLab(
          _selectedFacultyDepartment, _selectedLab)) {
        setState(() => _errorText =
            '$_selectedFacultyDepartment does not align with $_selectedLab.');
        return;
      }
    }

    if (_usesPin) {
      if (!RegExp(r'^\d{4}$').hasMatch(pin)) {
        setState(() => _errorText = 'Please enter a 4-digit PIN.');
        return;
      }
    } else {
      if (password.length < 4) {
        setState(
            () => _errorText = 'Password must be at least 4 characters.');
        return;
      }
    }

    setState(() {
      _isSubmitting = true;
      _errorText = null;
    });

    try {
      await syncLabsAndEquipmentFromSupabase(_db);
      final labId = labIdByName[_selectedLab] ?? 1;

      final existingByCode = await _db
          .from('users')
          .select('id')
          .ilike('user_code', userId)
          .maybeSingle();
      final existingByEmail = await _db
          .from('users')
          .select('id')
          .ilike('email', email)
          .maybeSingle();

      final duplicateLocal = registeredUsers.any((u) =>
          u.userId.toLowerCase() == userId.toLowerCase() ||
          u.email.toLowerCase() == email.toLowerCase());

      if (existingByCode != null || existingByEmail != null || duplicateLocal) {
        setState(() {
          _errorText = 'An account with this ID or email already exists.';
          _isSubmitting = false;
        });
        return;
      }

      if (!_usesPin && password.length >= 6) {
        try {
          await _db.auth.signUp(
            email: email,
            password: password,
            data: {
              'full_name': fullName,
              'user_code': userId,
              'role': _selectedRole,
              'lab_id': labId,
            },
          );
        } catch (_) {
          // Continue saving profile to public.users table if Auth signup is disabled/rate-limited
        }
      }

      final payload = <String, dynamic>{
        'user_code': userId,
        'full_name': fullName,
        'email': email,
        'role': _selectedRole,
        'lab_id': labId,
        'department': (dept == null || dept.isEmpty) ? null : dept,
        'password': _usesPin ? null : password,
        'security_pin': _usesPin ? pin : null,
      };

      final insertedRow =
          await _db.from('users').insert(payload).select().maybeSingle();

      final newUser = insertedRow != null
          ? _appUserFromDbRow(insertedRow)
          : AppUser(
              userId: userId,
              fullName: fullName,
              email: email,
              password: _usesPin ? null : password,
              role: _selectedRole,
              labName: _selectedLab,
              department: (dept == null || dept.isEmpty) ? null : dept,
              securityPin: _usesPin ? pin : null,
            );

      registeredUsers.removeWhere((u) =>
          u.email.toLowerCase() == newUser.email.toLowerCase() ||
          u.userId.toLowerCase() == newUser.userId.toLowerCase());
      registeredUsers.add(newUser);
      currentUserNotifier.value = newUser;

      try {
        await _db.from('audit_logs').insert({
          'lab_id': labId,
          'action_type': 'SIGNUP',
          'summary':
              '${newUser.fullName} (${newUser.role}) registered in ${newUser.labName}.',
        });
      } catch (_) {}

      addAuditLog(
        actorName: newUser.fullName,
        actorRole: newUser.role,
        labName: newUser.labName,
        actionType: 'SIGNUP',
        summary:
            '${newUser.fullName} (${newUser.role}) registered in ${newUser.labName}.',
      );

      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const DashboardScreen()),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorText = 'Could not create account: $e';
        _isSubmitting = false;
      });
    }
  }

  Future<void> _submitLogin() async {
    if (_isSubmitting) return;

    final emailOrId = _emailController.text.trim();
    final password = _passwordController.text.trim();
    final pin = _pinController.text.trim();

    if (emailOrId.isEmpty) {
      setState(() => _errorText = 'Please enter your email or ID.');
      return;
    }

    if (_usesPin) {
      if (!RegExp(r'^\d{4}$').hasMatch(pin)) {
        setState(() => _errorText = 'Please enter your 4-digit PIN.');
        return;
      }
    } else {
      if (password.isEmpty) {
        setState(() => _errorText = 'Please enter your password.');
        return;
      }
    }

    setState(() {
      _isSubmitting = true;
      _errorText = null;
    });

    try {
      await syncLabsAndEquipmentFromSupabase(_db);
      final expectedLabId = labIdByName[_selectedLab];

      Map<String, dynamic>? row;
      if (emailOrId.contains('@')) {
        row = await _db
            .from('users')
            .select('*')
            .ilike('email', emailOrId)
            .maybeSingle();
      } else {
        row = await _db
            .from('users')
            .select('*')
            .ilike('user_code', emailOrId)
            .maybeSingle();
      }

      AppUser? matched;
      if (row != null) {
        final candidate = _appUserFromDbRow(row);
        final rowLabId = row['lab_id'] as int?;
        final roleMatches = candidate.role == _selectedRole;
        final labMatches = candidate.labName == _selectedLab ||
            (expectedLabId != null && rowLabId == expectedLabId);
        final credMatches = _usesPin
            ? candidate.securityPin == pin
            : (candidate.password == null ||
                candidate.password!.isEmpty ||
                candidate.password == password);

        if (roleMatches && labMatches && credMatches) {
          matched = candidate;
        }
      }

      if (matched == null) {
        matched = registeredUsers.cast<AppUser?>().firstWhere(
          (u) {
            if (u == null) return false;
            if (u.role != _selectedRole || u.labName != _selectedLab) {
              return false;
            }
            final idOrEmailMatches =
                u.email.toLowerCase() == emailOrId.toLowerCase() ||
                    u.userId.toLowerCase() == emailOrId.toLowerCase();
            if (!idOrEmailMatches) return false;
            if (_usesPin) {
              return u.securityPin == pin;
            }
            return u.password == password;
          },
          orElse: () => null,
        );
      }

      if (matched == null) {
        setState(() {
          _errorText =
              'Account not found or credentials do not match selected role and lab.';
          _isSubmitting = false;
        });
        return;
      }

      if (!_usesPin && matched.email.contains('@') && password.isNotEmpty) {
        try {
          await _db.auth.signInWithPassword(
            email: matched.email,
            password: password,
          );
        } catch (_) {
          // Allow login if user is authenticated via public.users record
        }
      }

      currentUserNotifier.value = matched;
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const DashboardScreen()),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorText = 'Sign-in error: $e';
        _isSubmitting = false;
      });
    }
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _userIdController.dispose();
    _emailController.dispose();
    _departmentController.dispose();
    _passwordController.dispose();
    _pinController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFDF2F8),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFFFCE7F3),
              Color(0xFFF8FAFC),
              Color(0xFFF3E8FF),
            ],
          ),
        ),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final isWide = constraints.maxWidth >= 740;
                  final brandCard = _buildBrandPanel();
                  final formCard = _buildFormPanel();

                  if (isWide) {
                    return Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.pink.shade900.withValues(alpha: 0.08),
                            blurRadius: 24,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(flex: 5, child: brandCard),
                            Expanded(flex: 6, child: formCard),
                          ],
                        ),
                      ),
                    );
                  }

                  return Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.pink.shade900.withValues(alpha: 0.08),
                          blurRadius: 24,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        brandCard,
                        formCard,
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBrandPanel() {
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFBE185D),
            Color(0xFFEC4899),
          ],
        ),
        borderRadius: BorderRadius.all(Radius.circular(24)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(
              Icons.science_rounded,
              color: Colors.white,
              size: 32,
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'SENTINA',
            style: TextStyle(
              color: Colors.white,
              fontSize: 30,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.5,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Medical Lab • Computer Lab • Culinary Lab',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.94),
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Centralized laboratory equipment borrowing, reservation scheduling, and live inventory tracking across campus labs.',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.9),
              fontSize: 13,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 22),
          _featureItem(
            icon: Icons.event_available_rounded,
            title: 'Urgent & Reserved Borrowing',
            subtitle:
                'Request immediate lab gear or schedule ahead with the built-in calendar picker.',
          ),
          const SizedBox(height: 14),
          _featureItem(
            icon: Icons.inventory_2_outlined,
            title: 'Live Stock & Condition Status',
            subtitle:
                'View available units per equipment, safety guidelines, and real-time lab updates.',
          ),
        ],
      ),
    );
  }

  Widget _featureItem({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: Colors.white, size: 20),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 13.5,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.9),
                  fontSize: 12.5,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAutofillSuggestionsBar() {
    final labMatches =
        registeredUsers.where((u) => u.labName == _selectedLab).toList();
    final suggestions = labMatches.isNotEmpty ? labMatches : registeredUsers;

    if (suggestions.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Quick Fill / Autofill Suggestions (Email / ID only):',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: Colors.grey.shade700,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: suggestions.take(4).map((acc) {
            return ActionChip(
              avatar: const Icon(Icons.auto_fix_high, size: 15),
              label: Text(
                '${acc.fullName} (${acc.role})',
                style: const TextStyle(fontSize: 11.5),
              ),
              backgroundColor: const Color(0xFFFDF2F8),
              side: BorderSide(color: Colors.pink.shade200),
              onPressed: () => _applyAutofillSuggestion(acc),
            );
          }).toList(),
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _buildFormPanel() {
    return Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Expanded(
                child: ChoiceChip(
                  label: const Center(
                    child: Text('Sign In',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 13)),
                  ),
                  selected: !_isSignUp,
                  selectedColor: const Color(0xFFFCE7F3),
                  onSelected: (_) => setState(() {
                    _isSignUp = false;
                    _errorText = null;
                  }),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ChoiceChip(
                  label: const Center(
                    child: Text('Create Account',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 13)),
                  ),
                  selected: _isSignUp,
                  selectedColor: const Color(0xFFFCE7F3),
                  onSelected: (_) => setState(() {
                    _isSignUp = true;
                    _errorText = null;
                  }),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            _isSignUp ? 'Register to Sentina' : 'Sign in to Sentina',
            style: const TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w800,
              color: Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: _selectedRole,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Role',
                    isDense: true,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  items: _roles
                      .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() {
                        _selectedRole = val;
                        _errorText = null;
                      });
                    }
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: _selectedLab,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Laboratory',
                    isDense: true,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  items: _labs
                      .map((l) => DropdownMenuItem(value: l, child: Text(l)))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() {
                        _selectedLab = val;
                        _errorText = null;
                      });
                      _syncUsersFromSupabase();
                    }
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (!_isSignUp) _buildAutofillSuggestionsBar(),
          if (_isSignUp) ...[
            TextField(
              controller: _fullNameController,
              decoration: InputDecoration(
                labelText: 'Full Name',
                prefixIcon: const Icon(Icons.person_outline, size: 20),
                isDense: true,
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 12),
            if (_selectedRole == 'Lab Technician')
              TextField(
                controller: _userIdController,
                decoration: InputDecoration(
                  labelText: _idLabelForRole(_selectedRole),
                  prefixIcon: const Icon(Icons.badge_outlined, size: 20),
                  isDense: true,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
              )
            else
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _userIdController,
                      decoration: InputDecoration(
                        labelText: _idLabelForRole(_selectedRole),
                        prefixIcon: const Icon(Icons.badge_outlined, size: 20),
                        isDense: true,
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _selectedRole == 'Faculty'
                        ? DropdownButtonFormField<String>(
                            value: _selectedFacultyDepartment,
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: 'Department',
                              isDense: true,
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12)),
                            ),
                            items: _facultyDepartments
                                .map((d) => DropdownMenuItem(
                                      value: d,
                                      child: Text(
                                        d,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 12.5),
                                      ),
                                    ))
                                .toList(),
                            onChanged: (val) {
                              if (val != null) {
                                setState(
                                    () => _selectedFacultyDepartment = val);
                              }
                            },
                          )
                        : TextField(
                            controller: _departmentController,
                            decoration: InputDecoration(
                              labelText: 'Course & Section',
                              prefixIcon:
                                  const Icon(Icons.school_outlined, size: 20),
                              isDense: true,
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12)),
                            ),
                          ),
                  ),
                ],
              ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _emailController,
            decoration: InputDecoration(
              labelText: _isSignUp ? 'Email Address' : 'Email or ID',
              prefixIcon: const Icon(Icons.email_outlined, size: 20),
              isDense: true,
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          const SizedBox(height: 12),
          if (_usesPin)
            TextField(
              controller: _pinController,
              obscureText: _obscureAuth,
              maxLength: 4,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: '4-Digit PIN',
                counterText: '',
                prefixIcon: const Icon(Icons.pin_outlined, size: 20),
                suffixIcon: IconButton(
                  icon: Icon(_obscureAuth
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined),
                  onPressed: () => setState(() => _obscureAuth = !_obscureAuth),
                ),
                isDense: true,
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            )
          else
            TextField(
              controller: _passwordController,
              obscureText: _obscureAuth,
              decoration: InputDecoration(
                labelText: 'Password',
                prefixIcon: const Icon(Icons.lock_outline, size: 20),
                suffixIcon: IconButton(
                  icon: Icon(_obscureAuth
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined),
                  onPressed: () => setState(() => _obscureAuth = !_obscureAuth),
                ),
                isDense: true,
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          if (_errorText != null) ...[
            const SizedBox(height: 10),
            Text(
              _errorText!,
              style: const TextStyle(
                color: Colors.redAccent,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _isSubmitting
                ? null
                : (_isSignUp ? _submitSignUp : _submitLogin),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFBE185D),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            child: _isSubmitting
                ? const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(
                    _isSignUp ? 'Create Account' : 'Sign In',
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 14),
                  ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _isSubmitting
                ? null
                : () {
                    setState(() {
                      _isSignUp = !_isSignUp;
                      _clearFields();
                    });
                  },
            child: Text(
              _isSignUp
                  ? 'Already have an account? Sign in'
                  : 'No account yet? Create one',
              style: const TextStyle(fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}