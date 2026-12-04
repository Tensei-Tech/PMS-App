// test/folder_tab_label_test.dart
// Crime Against Women section tabs show without the "CAW - " prefix.
import 'package:flutter_test/flutter_test.dart';
import 'package:khakhi_diary/widgets/dynamic_form/dynamic_form_screen.dart';

void main() {
  test('CAW prefix is dropped from the tab text only', () {
    expect(folderTabLabel('CAW - Victims'), 'Victims');
    expect(folderTabLabel('CAW - Victim Details'), 'Victim Details');
    expect(folderTabLabel('CAW - Acid Attack / Serious Physical Assault'),
        'Acid Attack / Serious Physical Assault');
    expect(folderTabLabel('CAW-Cyber Crime'), 'Cyber Crime');
    // Other names stay as they are
    expect(folderTabLabel('Registration Info'), 'Registration Info');
    expect(folderTabLabel('Crime Spot - CAW'), 'Crime Spot - CAW');
  });
}
