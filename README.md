# Control Systems LMS

A learning app for one Control Systems class, on Android phones and in the browser.

- **Course**: announcements (with an attached file); units (CO-tagged) with **uploaded files** (PDF, Word, PowerPoint,
  Excel, photos — several at once with *Upload files*), notes, PDF links (Google Drive), video links (YouTube) and web links
- **Simulators** (work offline): second-order step response (ζ, ωn), Bode plot with gain/phase margins,
  root locus with marginal gain Kc, PID tuner with closed-loop step response
- **Quizzes**: MCQ and numerical questions (with % tolerance), CO tags, timer, open/close times, one attempt,
  starter question bank (22 questions, CO1–CO5); answers stay hidden from students until the teacher releases results
- **Assignments**: deadline, marks, CO, attached question paper; students **upload their work** (PDF/photo/Word),
  a Drive link and/or text; teacher opens the file and marks with feedback
- **Attendance**: teacher starts a class and shows a QR code that changes every 10 seconds; students scan it with
  their own phone (a forwarded photo stops working); manual marking; student attendance %
- **Results**: per-student attendance, quiz and assignment marks, internal %, **CO attainment** (target 60%,
  levels 1–3) and CSV export for NBA/NAAC files
- **Reminders** on the phone: quiz opening / closing, assignment due tomorrow and in 2 hours

The first account created becomes the **teacher**. Everyone else who signs up is a **student**.
The teacher can make another account a teacher in profile → Students & teachers.

## Set-up (once)

1. Firebase project (free plan): Authentication → Email/Password on; Firestore database (production mode);
   Authentication → Settings → Authorized domains → add `<your-github-name>.github.io`.
2. Firestore → Rules: paste `firestore.rules` from this repository → Publish.
3. Register an Android app with package name `edu.college.lms.control_systems`, download `google-services.json`
   and put it in the root of this repository.
4. Every push to `main` builds:
   - the APK: `https://github.com/<owner>/<repo>/releases/latest/download/Control-Systems.apk`
   - the web app: `https://<owner>.github.io/<repo>/` (turn on Settings → Pages → Deploy from branch → `gh-pages`)

## File attachments

Files are kept in Firestore itself (split into 700 KB parts), so the project stays on the free **Spark** plan —
no Cloud Storage or Blaze plan needed. Limits: **10 MB per file**; the free plan has 1 GiB of Firestore storage
and 50,000 reads a day (opening a 5 MB file uses about 16 reads), which is plenty for one class.
Compress large PDFs (e.g. ilovepdf.com) or split them by unit. Deleting a material, announcement or assignment
also deletes its files. After updating the app, paste the new `firestore.rules` again (Firestore → Rules → Publish).

## Polynomials in the simulators

Type coefficients from the highest power: `1 3 2 0` = s³ + 3s² + 2s.
