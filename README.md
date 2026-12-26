# Spendly: Expense Manager for iOS

A native SwiftUI app to track expenses with custom categories and subcategories, budgets, filters
and charts. All data stays on the device (SwiftData).

## Requirements

- macOS with **Xcode 16 or later**
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) 2.46 or later: `brew install xcodegen`
- iOS **17.0+** device or simulator

## Build and run

The Xcode project is not in the repository. XcodeGen makes it from `project.yml`.

1. Make the project:

   ```bash
   xcodegen generate
   ```

2. Open `Spendly.xcodeproj` in Xcode.
3. Select an iPhone simulator and press **⌘R**.

To run on your own device, add your team and a bundle identifier that you own to the `Spendly` target
in `project.yml`, then run `xcodegen generate` again:

```yaml
        DEVELOPMENT_TEAM: ABCDE12345
        PRODUCT_BUNDLE_IDENTIFIER: com.yourname.spendly
```

To run the tests, press **⌘U** in Xcode, or run:

```bash
xcodebuild test -project Spendly.xcodeproj -scheme Spendly -destination "platform=iOS Simulator,name=iPhone 17"
```

Change build settings in `project.yml`, not in Xcode. `xcodegen generate` replaces the project and
removes changes that you made in Xcode. New source files under `Spendly/` do not need a new project,
because the project uses a synchronized folder.

## Keep the app installed with a free Apple ID

With a free Apple ID, Xcode signs the app with a provisioning profile that expires after 7 days.
Then the app does not open until you install it again. Two scripts in `scripts/` do this for you.
They build `origin/main` of this repository with the bundle identifier and team in `project.yml`.

- `install-on-iphone.sh <device-id>` builds the app from a clean checkout in
  `~/Library/Application Support/Spendly` and installs it over the app on the iPhone. Your data
  stays. Get the device ID from `xcrun devicectl list devices`.
- `setup-auto-reinstall.sh <device-id>` adds a launchd agent that runs the install script every
  30 minutes from 08:15 to 22:45. It installs again only when the installed build has 2 days or
  less left. When the iPhone cannot be reached, it skips and tries again at the next run. It logs
  to `~/Library/Application Support/Spendly/reinstall.log` and shows a macOS notification for each
  install or failure, and when the build has less than 6 hours left and the iPhone cannot be
  reached.

The iPhone must be on the same network as the Mac, with **Connect via network** turned on for it in
Xcode → Window → Devices and Simulators.

## Features

**Overview**
- Month switcher, total spent, and the change against the previous month
- An eye button that hides the amounts on the Overview and in expense lists
- Overall monthly budget progress, with what is left for each remaining day
- Spending chart: the running total against the month before, daily spending with an average line,
  or totals for the last 6 months
- From the 6 months view, tap See all for Trends: monthly totals for the last 6 or 12 months, for
  all categories or one category, with the change against the month before. One category can also
  be broken down by subcategory. Tap a month to see its expenses.
- Categories: an interactive donut chart (tap a slice to see its subcategories), then one row for
  each category with its last 6 months, the change and its budget progress. A subcategory with a
  budget shows its progress too.
- Still to come: the repeats left in the current month, with their total
- Recent expenses and stat tiles (count, daily average, largest)

**Compare**
- Two weeks, months or years side by side, opened from the Categories card on the Overview
- Totals, a running-total chart, and the biggest changes by category, subcategory or payment method
- While a period is still running, both can be cut to the same days

**Expenses**
- Add, edit, duplicate and delete expenses (swipe actions and context menu)
- Fields: amount, title, date and time, category and subcategory, payment method, tags, notes,
  repeat
- A new expense starts with no category. A title that you used before suggests its category.
  It starts with the payment method of the expense you saved last.
- A new expense offers chips for up to 6 titles used often in the last 90 days, to fill it with one tap
- Recurring expenses (daily, weekly, every 2 weeks, monthly, yearly) are created automatically when due
- A tab for each month and All time, one-tap category chips, and one list with the date under each amount
- The total stays above the tab bar, with the change against the month before, or the monthly
  average for All time. Its eye button hides the amounts here and on the Overview.
- Search across title, notes, category, tags, payment method and amount, in every month
- Filters: date period (presets or custom range), categories and subcategories (several at once,
  including Uncategorized), amount range, payment methods, tags, and recurring only
- Other active filters show as removable chips
- Sort by date, amount, title or category, with a total for each month or category
- Expenses in a subcategory show its path, such as Food & Dining › Coffee. A list for one category
  shows its budget.
- Export the filtered results to CSV

**Shortcuts and the Action button**
- **Add Expense** opens the app on a new expense. With the app lock on, it waits until you unlock.
  When a sheet is already open, it stays as it is.
- **Log Expense** saves an amount, with an optional title and category, without opening the app.
  With no category, it uses the one that the title suggests.

**Categories**
- Create custom categories with a name, color (palette or custom) and SF Symbol icon
- Subcategories, one level deep, such as Coffee or Fuel. A subcategory uses the color of its
  parent and can have its own budget, which also counts toward the parent's budget.
- Optional monthly budget for each category, with progress
- Categories are sorted by what you spent on them this month
- Tap a category to open its detail screen: spending for each month, the change against the month
  before, the budget, a breakdown by subcategory, and its expenses
- Swipe left to delete a category. When you delete a category, you can keep its expenses as
  Uncategorized or delete them too. When you delete a subcategory, its expenses move to the parent.
- Touch and hold a category to open, edit or delete it, add a subcategory, or show its expenses
  with all filters available

**Settings**
- Currency (any ISO currency), appearance (System, Light, Dark), and overall monthly budget
- Budget alerts, off by default: a notification when the monthly, a category or a subcategory budget
  reaches 80% and when it is used up, without amounts
- App lock with Face ID, Touch ID or the device passcode, at launch and when you come back to the
  app. While the app is locked, it is blurred under a frosted cover. The cover also hides open
  sheets and the app's picture in the app switcher.
- Export all expenses to CSV, delete all expenses

## Project structure

```
Spendly/
├── SpendlyApp.swift              App entry point and SwiftData container
├── Models/                       Expense, ExpenseCategory, PaymentMethod, Recurrence, versioned schema
├── Filtering/ExpenseFilter.swift Filter, sort and date-preset logic
├── Services/                     Recurring processor, budget alerts, CSV export, default categories, device authentication
├── Intents/                      App Shortcuts: Add Expense and Log Expense
├── Utilities/                    Settings keys, formatting, theme, preview data
├── Views/
│   ├── RootView.swift            Tab bar
│   ├── Dashboard/                Overview, charts, month summary, and trends
│   ├── Compare/                  Compare screen and the running-total chart
│   ├── Expenses/                 List, row, editor, filter sheet, filter chips
│   ├── Categories/               List, detail screen, category and subcategory editors
│   ├── Settings/                 Settings and currency picker
│   ├── Lock/                     App lock: gate, frosted overlay and its window
│   └── Components/               Shared UI (icons, chips, budget bar, stat tiles, flow layout)
└── Assets.xcassets               App icon and accent color
SpendlyTests/                     Swift Testing tests for calculations, filters, saving and migrations
scripts/                          Install and auto-reinstall scripts for an iPhone
```

## Notes

- On first launch, the app creates 10 suggested categories. You can edit or delete them.
- Changing the currency only changes how amounts are shown. It does not convert them.
