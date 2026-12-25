# My Secret Clinic

An open-source clinic and appointment manager built with Flutter. It works offline on one device with no database setup, and can optionally sync several devices.

[العربية](README.ar.md)

![Daily flow](docs/images/workflow.png)

> The pictures on this page are **illustrations** of the interface, not screenshots, and use sample data.

## Features

- **Appointments:** multiple doctors, weekly working hours, day overrides, breaks between sessions, exceptional bookings.
- **Patients:** medical history, allergies, medications, insurance, image attachments. Each doctor chooses which fields to show.
- **Medical reports:** templates for 20 specialties that you can edit, hide or extend. Send a saved report by WhatsApp, as an image (with photos) or as a PDF.
- **Finance:** ready treatment and material packs, profit report (PDF/CSV), payments, receipts, debts, stock and expenses.
- **Currencies:** one base currency plus others at rates you enter.
- **Messaging (optional):** WhatsApp reminders, WhatsApp Cloud API, Telegram bot, Gemini for friendlier bot wording.
- **Interface:** light and dark themes, animations (off when the device asks to reduce motion), Arabic and English.

## How it works

### Home
![Home screen](docs/images/home.png)

The home screen shows today's progress, quick actions, and the **Day pulse** bar: booked and free time within working hours.

### First-time setup
![Specialty, prices and currencies](docs/images/setup.png)

1. Enter the clinic name and your name.
2. Open **Settings → Templates and specialties** and turn on your specialty. Its treatments and materials are added with zero prices.
3. Tap **Fill in prices** and type your amounts.
4. Optional: add currencies under **Finance → Materials → Currencies**.

Pack quantities are rough starting estimates. Review them before relying on cost or profit figures.

### Diagnosis and sending
![Report and sending](docs/images/diagnosis.png)

1. Open a patient (or use **New medical report** on the home screen) and pick a template.
2. Fill it in and tap **Save**.
3. Tap **Send diagnosis** and choose text, image or PDF.

Text opens the patient's WhatsApp chat. Images and PDFs go through the device share sheet, so you pick the recipient yourself: check the name before sending. Secretaries cannot see medical reports.

> Template, specialty and treatment names, template fields, report headings and patient messages are currently **Arabic**, even when the interface is in English. Templates are only field headings, not medical guidance.

## Download and run

1. Push this repository to GitHub. Check that the hidden `.github` folder is included.
2. GitHub Actions builds Android, Web and Windows.
3. Open **Releases** and download `My-Secret-Clinic.apk` (Android) or `My-Secret-Clinic-Windows.zip`.
4. Install, enter the clinic name and your name, and start.

No variables or database are needed. Data stays on the device, so **save a backup regularly** (Settings → Backup). Uninstalling the app deletes the data.

### Signing key warning

`tool/debug.keystore` is a shared development key with a public password. Anyone who has this repository can sign an APK that Android accepts as an update to yours. Before distributing a public app, replace it with your own private key stored outside the repository.

## Optional: sync several devices

![Architecture](docs/images/architecture.png)

Local data is **not** moved to the cloud automatically.

1. Create a Supabase project and run the files in `supabase/migrations/` in order (`0001` to `0006`).
2. In Supabase Authentication, disable public sign-up and create users manually.
3. Create a PowerSync instance following the [Supabase guide](https://docs.powersync.com/integrations/supabase/guide) and paste `supabase/powersync/sync-config.yaml`.
4. In GitHub → Settings → Secrets and variables → Actions → **Variables**, add `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY` and `POWERSYNC_URL`. Never add the `service_role` key.
5. Run the build again.

## Optional: messaging

| Option | Where | Notes |
|---|---|---|
| Manual WhatsApp reminder | Appointment menu or the bell icon | No setup |
| WhatsApp Cloud API | Bell icon → key icon | Needs a permanent token, phone number ID and an approved 3-variable template. Messages may be paid. Sending only |
| In-app Telegram bot | Settings → Bot and integrations | Works while the app is open, on one device only |
| Reply server | `server/` (Dockerfile) | Always-on HTTPS host, single instance. Set the variables from `.env.example`; never commit `.env` |

Gemini only rephrases the bot's fixed sentences. Patient data is not sent to it. The [Gemini API terms](https://ai.google.dev/gemini-api/terms) restrict services likely to be used by people under 18, so use the rule-based bot in paediatric clinics.

API keys and tokens entered in the app are stored unencrypted on that device.

## Add a language

All interface text is in `assets/i18n/strings.csv`. The `key` column is the Arabic source text.

1. Add a column named with the language code, for example `tr`.
2. Fill in `@name` (the language's own name) and `@dir` (`ltr` or `rtl`).
3. Translate the rows. Keep `{0}`, `{1}` unchanged. Empty cells fall back to Arabic.

## Project layout

| Path | Contents |
|---|---|
| `lib/domain` | Scheduling, costing, templates and packs (pure Dart) |
| `lib/data` | Local database, sync, repositories, bot |
| `lib/features` | Screens |
| `supabase` | Schema, permissions, sync rules |
| `server` | Optional reply server |
| `test` | Unit tests |

## Current limitations

- Attachments are images only.
- In cloud mode, secretaries can still see the basic medical history in the patient file.
- Local data is not encrypted: protect the device with a screen lock.
- The web version needs a connection to be reopened.
- iOS is not built by the workflow (Apple signing required).

## Contributing

Issues and pull requests are welcome. Run `flutter analyze` and `flutter test` before opening one.
