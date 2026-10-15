import 'package:flutter/material.dart';

import '../../api.dart';
import '../../constants.dart';
import '../../theme.dart';
import '../../widgets.dart';

/// FR-12: the admin checks restaurants and charities by hand, then approves or rejects them.
class VerificationsScreen extends StatefulWidget {
  const VerificationsScreen({super.key});

  @override
  State<VerificationsScreen> createState() => _VerificationsScreenState();
}

class _VerificationsScreenState extends State<VerificationsScreen> {
  List pending = [];
  bool loading = true;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final res = await Api.instance.get('/admin/verifications');
      if (mounted) setState(() => pending = res);
    } catch (e) {
      if (mounted) showMessage(context, e, error: true);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> decide(Map user, bool approve) async {
    try {
      final action = approve ? 'approve' : 'reject';
      await Api.instance.post('/admin/verifications/${user['User_ID']}/$action');
      if (mounted) showMessage(context, approve ? 'تم توثيق ${user['Name']}' : 'تم رفض ${user['Name']}');
      load();
    } catch (e) {
      if (mounted) showMessage(context, e, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator.adaptive());
    return RefreshIndicator(
      onRefresh: load,
      child: pending.isEmpty
          ? const EmptyState(icon: Icons.verified_outlined, text: 'لا توجد طلبات توثيق جديدة')
          : ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: pending.length,
              itemBuilder: (_, i) {
                final u = pending[i];
                final isRestaurant = u['User_Type'] == 'RESTAURANT';
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Icon(isRestaurant ? Icons.storefront : Icons.volunteer_activism, color: AppColors.olive),
                          const SizedBox(width: 8),
                          Expanded(child: Text(u['Name'], style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold))),
                          Text(userTypeNames[u['User_Type']] ?? ''),
                        ]),
                        const SizedBox(height: 8),
                        if (isRestaurant) Text('السجل التجاري: ${u['Commercial_Register']}'),
                        if (!isRestaurant) Text('رقم الترخيص: ${u['License_Number']}'),
                        if (!isRestaurant) Text('المفوّض: ${u['Authorized_Person'] ?? ''}'),
                        if (u['Email'] != null) Text('البريد: ${u['Email']}'),
                        if (u['Phone'] != null) Text('الجوال: ${u['Phone']}'),
                        Text('تاريخ الطلب: ${formatTime(u['Created_At'])}', style: const TextStyle(color: Colors.black54)),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          alignment: WrapAlignment.end,
                          children: [
                            CardButton(label: 'رفض', outlined: true, onPressed: () => decide(u, false)),
                            CardButton(label: 'توثيق', onPressed: () => decide(u, true)),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class UsersScreen extends StatefulWidget {
  const UsersScreen({super.key});

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  List users = [];
  String? type;
  bool loading = true;

  static const verificationNames = {'PENDING': 'قيد المراجعة', 'APPROVED': 'موثّق', 'REJECTED': 'مرفوض'};

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final res = await Api.instance.get('/admin/users', query: type == null ? null : {'user_type': type!});
      if (mounted) setState(() => users = res);
    } catch (e) {
      if (mounted) showMessage(context, e, error: true);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> setActive(Map user, bool active) async {
    try {
      await Api.instance.patch('/admin/users/${user['User_ID']}', {'is_active': active});
      load();
    } catch (e) {
      if (mounted) showMessage(context, e, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.all(8),
          child: Row(
            children: [
              for (final entry in {null: 'الكل', ...userTypeNames}.entries)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: Text(entry.value),
                    selected: type == entry.key,
                    onSelected: (_) {
                      setState(() => type = entry.key);
                      load();
                    },
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: loading
              ? const Center(child: CircularProgressIndicator.adaptive())
              : RefreshIndicator(
                  onRefresh: load,
                  child: users.isEmpty
                      ? const EmptyState(icon: Icons.people_outline, text: 'لا يوجد مستخدمون')
                      : ListView.builder(
                    itemCount: users.length,
                    itemBuilder: (_, i) {
                      final u = users[i];
                      // MySQL sends booleans as 1/0
                      final active = u['Is_Active'] == 1 || u['Is_Active'] == true;
                      return SwitchListTile.adaptive(
                        value: active,
                        // admin accounts stay active, so the admin can never lock itself out
                        onChanged: u['User_Type'] == 'ADMIN' ? null : (v) => setActive(u, v),
                        title: Text(u['Name']),
                        subtitle: Text('${userTypeNames[u['User_Type']]} • ${verificationNames[u['Verification_Status']]}\n'
                            '${u['Email'] ?? u['Phone'] ?? ''}'),
                        isThreeLine: true,
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }
}
