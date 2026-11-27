# Testing Count My Hours

Count My Hours keeps a record of your shifts and checks it against your pay stub.

## Open it

- Web. Open [Count My Hours](https://count-my-hours.web.app) in Chrome.
- Android. Open the supplied `app-release.apk` from **Files**, then **Downloads**. If Android asks, press **Settings** and turn on **Allow from this source**. Open the file again, then press **Install** and **Open**. The release receipt lists the file name.
- iPhone. There is no TestFlight link. Build the app from this repo on a Mac with Xcode, as **iPhone** in `README.md`
  says. It needs iOS 26 or newer. Model answers need your own Firebase config file in the build.

## Before you start

Start with a new workspace. You can do the shift and stub steps as a guest. Cloud help asks whether you are 18 or older and where you live. Sync starts on, so the workspace also goes to your own guest account. You can turn it off in **More** after setup. Use the practice data below.

## Test steps on web and Android

1. Take the tour. The first card says **Your hours, kept by you.** Press **Next** twice. The third card says **Works with no signal.**
2. Set up your hours. Press **Start**. Enter **My job** for the workspace and **15** for the pay rate. Use **USD**, **Every 2 weeks**, November 2, 2026 as the first day of the pay period, and Monday as the first day of the work week. Enter **Alex** and **Bayside Grocers** in the two name fields. Press **Start**. You should see **Week**. Now open **More**, then **On device model**. If it says **Ready. Works with no signal.**, go on. If it shows **Get the model**, press it and wait for **Ready**. If it says the device or browser has no on device model, use the time pickers for the first practice shift and **Type** on the stub screen. The other shifts are still read by rules. Press **Week** to go back.
3. Read a shift with the device model. Turn off Wi Fi and mobile data, or turn on airplane mode with Wi Fi off. Look for **Offline**. Press **Add a shift**. Enter the first line below and press **Read shift**. Look for November 2, 9:00 AM, 5:30 PM, and **On this device**. Press **Save**. On web, press **Back** after the saved shift opens. On Android, saving returns you to **Week**.
4. Read with rules. Stay offline. Open **Add a shift** and enter the second line below. Press **Read shift**. Look for November 3, 9:00 AM, 6:00 PM, and **Read by rules**. Save it, then repeat with the last two practice shifts. **Week** opens on the week of your latest shift, so it shows the week of Nov 9 even in December. Use the arrows to see the week of Nov 2. The app should ask to send nothing. Open **More**, then **Ledger**. Only the first shift adds to the model answer counts. Rules use the written line directly.
5. Check a pay stub while offline. On **Week**, press **Check a pay stub**, then **Paste**. Paste the stub below and press **Paste** again. You should see 32 regular hours and **On this device**. Press **Check pay stub**. The verdict should say **Paid 32 h. You logged 35.5 h. $52.50 short.** You should see no request to send.
6. Go online and turn on cloud help. From the verdict, return to **Week** and open **More**. Turn on **Cloud help** and press **Continue**. If eligible, answer the two questions with your own details and press **Continue**. **Cloud help** should be on. Return to **Week**.
7. Read a rule page. Open **More**, then **Rules**, and press **Add an official page**. Enter **Example source** and paste the practice page below. Press **Read page**. **What goes up** should show the page. Press **Send**. Under **Rules from your pages**, look for a **Pay stub** card that quotes words from the page, such as **list hours on the pay stub**, with the source **Example source**. Look for **In the cloud**.
8. Draft a note to payroll. Press **Stubs** and choose **Nov 2 to Nov 15**. Press **Write to payroll**, then **Write**. Read **What goes up** and press **Send**. Look for **In the cloud**, a subject that names the pay period (such as **Hours for Nov 2 to Nov 15**), and a note that asks about the $52.50 gap. Leave the note as a draft.

## Check a written break

Stay offline in **Add a shift**. Enter **Worked Tuesday Nov 17 from 9 am to 5:30 pm, 30 min unpaid lunch** and press **Read shift**. In 2026, the fields show November 17, 9:00 AM, 5:30 PM and a 30 minute unpaid break. Look for **Read by rules**. This is a separate check. Leave the draft unsaved to keep the practice total.

## Practice shifts

```text
2026-11-02: Started at 09:00 and finished at 17:30
2026-11-03 09:00 to 18:00
2026-11-09 09:00 to 18:00
2026-11-10 09:00 to 18:00
```

## Practice pay stub

```text
Start 2026-11-02
End 2026-11-15
Regular 32.00
Overtime 0.00
Rate $15.00
Gross pay $480.00
```

## Practice rule page

```text
This example says to list hours on the pay stub. Check the hours before paying.
```
