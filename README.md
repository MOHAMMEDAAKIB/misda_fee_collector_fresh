# MISDA Fee Collector

Flutter app for registering students and recording class-fee payments in Google
Sheets.

## Google Sheets setup

Create these tabs before launching the app. The app batch-reads all configured
tabs, so a missing or misspelled tab prevents refreshes from loading.

| Tab | Header columns |
|---|---|
| `Classes` | `class_name`, `code`, `status`, `type`, `term_months` |
| `Fees` | `class_name`, `from_month`, `fee` |
| `Payments` | `payment_id`, `reg_no`, `month`, `amount`, `paid_date`, `collected_by` |
| `DailyPayments` | `payment_id`, `reg_no`, `day`, `amount`, `paid_date`, `collected_by` |
| `DailyAttendance` | `attendance_id`, `reg_no`, `day`, `status`, `marked_date`, `marked_by` |
| `TermPayments` | `payment_id`, `reg_no`, `season_id`, `amount`, `paid_date`, `collected_by` |
| `Seasons` | `season_id`, `class_name`, `label`, `start_month`, `months`, `fee` |
| `Students` | `reg_no`, `name`, `phone`, `class_name`, `registered_date`, `status` |

Set `Classes` columns A-E to the listed order; blank values in the `type`
column are treated as `monthly`. Valid class types are `monthly`, `daily`, and
`term`. Term lengths are 4 or 6 months. Monthly fees and daily rates are
effective from their `from_month` onward. A season covers its start month and
the following `months - 1` months.

Format `Seasons` columns A and D, `DailyPayments` columns C and E, and
`DailyAttendance` column C, and `TermPayments` column E as **Plain text** so
Google Sheets preserves period keys exactly. Store months as `YYYY-MM` and
days as `YYYY-MM-DD`. DailyAttendance status is `present` or `absent`; later
rows override earlier rows for the same student and day.

## Run and validate

Run `flutter pub get`, then `flutter run`. Use `flutter analyze` and
`flutter test` for local checks.
