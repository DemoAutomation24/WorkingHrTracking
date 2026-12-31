/// An employee.
class AppUser {
  const AppUser(this.id, this.name, {this.ratePaise = 0});
  final int id;
  final String name;
  final int ratePaise; // per hour
}

/// The employee that exists on a new install and owns data from version 1.
const defaultUser = AppUser(1, 'Me');
