import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/settings_provider.dart';
import '../providers/student_provider.dart';
import 'register_student_screen.dart';
import 'student_detail_screen.dart';

class StudentListScreen extends StatefulWidget {
  const StudentListScreen({super.key});
  @override
  State<StudentListScreen> createState() => _State();
}

class _State extends State<StudentListScreen> {
  String _query = '';
  String? _className;
  String? _year;
  bool _showInactive = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<StudentProvider>().load();
      context.read<SettingsProvider>().load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final students = context.watch<StudentProvider>();
    final settings = context.watch<SettingsProvider>();

    final classNames = {
      ...settings.classes.map((classInfo) => classInfo.name),
      ...students.students
          .map((student) => student.className)
          .where((name) => name.isNotEmpty),
    }.toList()..sort();
    final years =
        students.students
            .map((student) => student.batchYear)
            .where((year) => year.isNotEmpty)
            .toSet()
            .toList()
          ..sort((a, b) => b.compareTo(a));

    final query = _query.trim().toLowerCase();
    final filteredStudents = students.students.where((student) {
      if (!_showInactive && !student.isActive) return false;
      if (_className != null && student.className != _className) return false;
      if (_year != null && student.batchYear != _year) return false;
      if (query.isEmpty) return true;
      return student.name.toLowerCase().contains(query) ||
          student.regNo.toLowerCase().contains(query) ||
          student.phone.contains(query);
    }).toList();
    final hasFilters = _className != null || _year != null || _showInactive;

    return Scaffold(
      appBar: AppBar(
        title: Text('Students (${filteredStudents.length})'),
        actions: [
          if (hasFilters)
            TextButton(
              onPressed: () => setState(() {
                _className = null;
                _year = null;
                _showInactive = false;
              }),
              child: const Text('Clear'),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.person_add),
        label: const Text('Register'),
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const RegisterStudentScreen()),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search name, reg number or phone',
                border: OutlineInputBorder(),
              ),
              onChanged: (value) => setState(() => _query = value),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButton<String?>(
                    isExpanded: true,
                    value: _className,
                    hint: const Text('All classes'),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('All classes'),
                      ),
                      for (final name in classNames)
                        DropdownMenuItem<String?>(
                          value: name,
                          child: Text(name),
                        ),
                    ],
                    onChanged: (value) => setState(() => _className = value),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButton<String?>(
                    isExpanded: true,
                    value: _year,
                    hint: const Text('All years'),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('All years'),
                      ),
                      for (final year in years)
                        DropdownMenuItem<String?>(
                          value: year,
                          child: Text(year),
                        ),
                    ],
                    onChanged: (value) => setState(() => _year = value),
                  ),
                ),
              ],
            ),
          ),
          SwitchListTile(
            dense: true,
            title: const Text('Show inactive students'),
            value: _showInactive,
            onChanged: (value) => setState(() => _showInactive = value),
          ),
          if (students.error != null)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(students.error!),
            ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: students.load,
              child: students.loading && students.students.isEmpty
                  ? const Center(child: CircularProgressIndicator())
                  : ListView.builder(
                      itemCount: filteredStudents.length,
                      itemBuilder: (_, index) {
                        final student = filteredStudents[index];
                        return ListTile(
                          leading: CircleAvatar(
                            child: Text(
                              student.name.isEmpty ? '?' : student.name[0],
                            ),
                          ),
                          title: Text(student.name),
                          subtitle: Text(
                            '${student.regNo} • ${student.className} • '
                            '${student.batchYear}'
                            '${student.isActive ? '' : ' • inactive'}',
                          ),
                          trailing: Text(student.phone),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  StudentDetailScreen(student: student),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
