class Project {
  Project({
    this.id,
    required this.name,
    this.client = '',
    this.budgetPaise = 0,
    this.estMinutes = 0,
    this.quotePaise = 0,
    this.completed = false,
  });

  final int? id;
  final String name;
  final String client;
  final int budgetPaise; // estimated cost, 0 = not set
  final int estMinutes; // estimated person-hours, 0 = not set
  final int quotePaise; // price charged to the client, 0 = not set
  final bool completed;

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'name': name,
        'client': client,
        'budget_paise': budgetPaise,
        'est_minutes': estMinutes,
        'quote_paise': quotePaise,
        'completed': completed ? 1 : 0,
      };

  factory Project.fromMap(Map<String, Object?> m) => Project(
        id: m['id'] as int?,
        name: m['name'] as String,
        client: (m['client'] as String?) ?? '',
        budgetPaise: (m['budget_paise'] as int?) ?? 0,
        estMinutes: (m['est_minutes'] as int?) ?? 0,
        quotePaise: (m['quote_paise'] as int?) ?? 0,
        completed: m['completed'] == 1,
      );
}

/// A line typed by hand: labour (hours x rate) or a fixed expense.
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

/// Labour on a project, from a Login/Logout or from a hand-typed line.
class WorkEntry {
  WorkEntry({
    required this.date,
    required this.start,
    required this.who,
    required this.task,
    required this.seconds,
    required this.costPaise,
    this.fromLogin = true,
    this.running = false,
  });

  final String date;
  final DateTime start;
  final String who;
  final String task;
  final int seconds;
  final int costPaise;
  final bool fromLogin;
  final bool running;
}

enum ProjectHealth { noEstimate, onTrack, nearLimit, over }

class ProjectData {
  ProjectData(this.project, this.tasks, [this.logged = const []]);
  final Project project;
  final List<ProjectTask> tasks; // hand-typed lines
  final List<WorkEntry> logged; // from Login/Logout

  /// All labour, oldest first.
  List<WorkEntry> get labour => [
        ...logged,
        for (final t in tasks.where((t) => !t.isExpense))
          WorkEntry(
              date: t.date,
              start: DateTime.parse(t.date),
              who: t.userName,
              task: t.name,
              seconds: t.minutes * 60,
              costPaise: t.costPaise,
              fromLogin: false),
      ]..sort((a, b) => a.start.compareTo(b.start));

  int get seconds => labour.fold(0, (sum, e) => sum + e.seconds);
  int get labourPaise => labour.fold(0, (sum, e) => sum + e.costPaise);
  int get expensePaise => tasks.fold(0, (sum, t) => sum + (t.fixedPaise ?? 0));
  int get costPaise => labourPaise + expensePaise;

  int get estSeconds => project.estMinutes * 60;
  int get remainingSeconds => estSeconds - seconds; // negative = overrun
  int get extraSeconds =>
      estSeconds > 0 && seconds > estSeconds ? seconds - estSeconds : 0;

  /// Cost of the hours worked after the estimate was used up.
  int get extraCostPaise {
    if (extraSeconds == 0) return 0;
    var used = 0;
    var cost = 0.0;
    for (final e in labour) {
      final beyond = used + e.seconds - estSeconds;
      if (beyond > 0 && e.seconds > 0) {
        final part = beyond < e.seconds ? beyond : e.seconds;
        cost += e.costPaise * part / e.seconds;
      }
      used += e.seconds;
    }
    return cost.round();
  }

  /// Positive = spent more than the estimated cost.
  int? get overBudgetPaise =>
      project.budgetPaise == 0 ? null : costPaise - project.budgetPaise;

  /// Negative = the project is losing money.
  int? get profitPaise =>
      project.quotePaise == 0 ? null : project.quotePaise - costPaise;

  /// Largest share used of the hour or cost estimate (1.0 = all of it).
  double get used {
    final hours = estSeconds == 0 ? 0.0 : seconds / estSeconds;
    final money =
        project.budgetPaise == 0 ? 0.0 : costPaise / project.budgetPaise;
    return hours > money ? hours : money;
  }

  ProjectHealth get health {
    if (estSeconds == 0 && project.budgetPaise == 0) {
      return ProjectHealth.noEstimate;
    }
    if (used > 1) return ProjectHealth.over;
    return used >= 0.8 ? ProjectHealth.nearLimit : ProjectHealth.onTrack;
  }
}
