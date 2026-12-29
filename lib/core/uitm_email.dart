/// New accounts must use a UiTM address (students or staff). Existing accounts
/// can still log in. Checked in the app only; Firestore rules don't enforce it.
bool isUitmEmail(String email) =>
    RegExp(r'^[^@\s]+@(student\.)?uitm\.edu\.my$', caseSensitive: false)
        .hasMatch(email.trim());

const uitmEmailMessage = 'Please use your UiTM email (@student.uitm.edu.my or @uitm.edu.my)';
