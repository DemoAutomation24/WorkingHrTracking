class Project {
  Project({
    this.id,
    required this.name,
    this.client = '',
    this.budgetPaise = 0,
    this.completed = false,
  });

  final int? id;
  final String name;
  final String client;
  final int budgetPaise; // 0 = no budget set
  final bool completed;

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'name': name,
        'client': client,
        'budget_paise': budgetPaise,
        'completed': completed ? 1 : 0,
      };

  factory Project.fromMap(Map<String, Object?> m) => Project(
        id: m['id'] as int?,
        name: m['name'] as String,
        client: (m['client'] as String?) ?? '',
        budgetPaise: (m['budget_paise'] as int?) ?? 0,
        completed: m['completed'] == 1,
      );
}

/// One costed line: either labour (hours x rate) or a fixed expense.
class ProjectTask {
  ProjectTask({
    this.id,
    required this.projectId,
    required this.name,
    this.userId,
    this.userName = '',
    required this.date,
    this.minutes = 0,
    this.ratePaise = 0,
    this.fixedPaise,
  });

  final int? id;
  final int projectId;
  final String name;
  final int? userId;
  final String userName; // kept even if the employee is later deleted
  final String date;
  final int minutes;
  final int ratePaise;
  final int? fixedPaise; // set for material / other expenses

  bool get isExpense => fixedPaise != null;
  int get costPaise => fixedPaise ?? (minutes * ratePaise / 60).round();

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'project_id': projectId,
        'name': name,
        'user_id': userId,
        'user_name': userName,
        'date': date,
        'minutes': minutes,
        'rate_paise': ratePaise,
        'fixed_paise': fixedPaise,
      };

  factory ProjectTask.fromMap(Map<String, Object?> m) => ProjectTask(
        id: m['id'] as int?,
        projectId: m['project_id'] as int,
        name: m['name'] as String,
        userId: m['user_id'] as int?,
        userName: (m['user_name'] as String?) ?? '',
        date: m['date'] as String,
        minutes: (m['minutes'] as int?) ?? 0,
        ratePaise: (m['rate_paise'] as int?) ?? 0,
        fixedPaise: m['fixed_paise'] as int?,
      );
}

class ProjectData {
  ProjectData(this.project, this.tasks);
  final Project project;
  final List<ProjectTask> tasks;

  int get costPaise => tasks.fold(0, (sum, t) => sum + t.costPaise);
  int get expensePaise => tasks.fold(0, (sum, t) => sum + (t.fixedPaise ?? 0));
  int get labourPaise => costPaise - expensePaise;
  int get minutes =>
      tasks.fold(0, (sum, t) => sum + (t.isExpense ? 0 : t.minutes));
}
