# Control Systems LMS

A learning app for one Control Systems class, on Android phones and in the browser.

- **Course**: announcements; units (CO-tagged) with notes, PDF links (Google Drive), video links (YouTube) and web links
- **Simulators** (work offline): second-order step response (ζ, ωn), Bode plot with gain/phase margins,
  root locus with marginal gain Kc, PID tuner with closed-loop step response
- **Quizzes**: MCQ and numerical questions (with % tolerance), CO tags, timer, open/close times, one attempt,
  starter question bank (22 questions, CO1–CO5); answers stay hidden from students until the teacher releases results
- **Assignments**: deadline, marks, CO; students submit a Drive link and/or text; teacher marks with feedback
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

## Polynomials in the simulators

Type coefficients from the highest power: `1 3 2 0` = s³ + 3s² + 2s.
