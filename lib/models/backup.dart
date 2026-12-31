import 'adjustment.dart';
import 'app_user.dart';
import 'project.dart';
import 'work_session.dart';

class Backup {
  Backup(this.users, this.sessions,
      {this.adjustments = const [],
      this.projects = const [],
      this.overtime = const Overtime()});
  final List<AppUser> users;
  final List<WorkSession> sessions;
  final List<Adjustment> adjustments;
  final List<ProjectData> projects;
  final Overtime overtime;
}

/// Hours per day beyond [afterMinutes] are paid at [percent]. 0 = no overtime.
class Overtime {
  const Overtime({this.afterMinutes = 0, this.percent = 200});
  final int afterMinutes;
  final int percent;
}
