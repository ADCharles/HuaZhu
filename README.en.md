# HuaZhu

[简体中文](README.md)

HuaZhu brings classes, exams and campus notices together for students at East China Jiaotong University. It runs on Android, iOS and Windows. Open the calendar to see where your next class meets, or switch to the weekly timetable to plan around labs and exams.

[Build and run](BUILD.en.md) · [HuaZhu Browser](https://github.com/ADCharles/HuaZhu-Browser) · [Report an issue](https://github.com/ADCharles/HuaZhu/issues)

<p align="center">
  <img src="docs/mobile-calendar.png" width="31%" alt="Today’s classes">
  <img src="docs/mobile-workbench.png" width="31%" alt="Campus services">
  <img src="docs/mobile-schedule.png" width="31%" alt="A day in the weekly timetable">
</p>

## Calendar and timetable

Pick a date to see classes and exams in order. Add a note to the day to keep track of assignments, lab groups or a change of classroom.

In the timetable, pick a semester and week, then switch between the daily agenda and the full week. You can show contact hours, credits and class group details separately. Exams, resits and labs each have their own schedule.

![Weekly timetable on Windows](docs/schedule.png)

## Grades and GPA planning

Compare credits and GPA by semester or academic year. Expand the course list for individual grades, or check credit requirements against your study plan.

While you wait for results, set a target GPA and enter an estimated score or letter grade for each pending course. The planner recalculates your semester and cumulative GPA as you edit.

![Grades and GPA estimates on Windows](docs/grades.png)

## Campus services

- Browse notices by category or title, preview attachments and export a notice as a PDF. Search across sheets to find an entry in a long spreadsheet.
- Check term dates and holidays, review student records and fitness results, or enter measurements and plot results for a physics lab.
- Look up contacts, check messages and continue a conversation.

On Windows, [HuaZhu Browser](https://github.com/ADCharles/HuaZhu-Browser) can open a page alongside the app. Keep the timetable in view while reading a registration notice and move the page to a separate window when you need more room.

## Assistant and appearance

The assistant supports follow-up questions and saved conversations. The Windows client can also connect an external assistant to HuaZhu and its browser.

Choose light or dark mode, adjust the text size or import a font. On Windows you can also choose from installed fonts.

## Running the public project

The public build opens the home screen of a [local sample account](BUILD.en.md). Names, student IDs, courses and grades in the screenshots are fictional. Notes and display preferences stay on your device.

The [build guide](BUILD.en.md) links to the main modules. The [request transport](lib/data/request_transport.dart) and [its tests](test/request_transport_test.dart) show how the app handles destinations, proxies and redirects.

[Contributing](CONTRIBUTING.md) · [License](LICENSE) · [Third-party notices](THIRD_PARTY_NOTICES.md)
