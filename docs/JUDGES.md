# Testing Count My Hours

Count My Hours keeps a record of your shifts and checks it against your pay stub.

## Open it

- Web. Open [Count My Hours](https://count-my-hours.web.app) in Chrome. The [judges preview](https://count-my-hours--judges-9obuqwjs.web.app) expires November 29, 2026.
- Android. Open the supplied `app-release.apk` from **Files**, then **Downloads**. If Android asks, press **Settings** and turn on **Allow from this source**. Open the file again, then press **Install** and **Open**. The release receipt lists the file name.

## Before you start

Start with a new workspace. You can do the shift and stub steps as a guest. Cloud help asks whether you are 18 or older and where you live. Keep sync off and use the practice data below.

For the offline steps, first go to **More**, then **On device model**. Wait until it says the model is ready. If the device has no model, use the shift time pickers and **Type** on the stub screen. Those controls still let you check the gap.

## Test steps on web and Android

1. Take the tour. The first card says **Your hours, kept by you.** Press **Next** twice. The third card says **Works with no signal.**
2. Set up your hours. Press **Start**. Enter **My job** for the workspace and **15** for the pay rate. Use **USD**, **Every 2 weeks**, November 2, 2026 as the first day of the pay period, and Monday as the first day of the work week. Enter **Alex** and **Payroll** in the two name fields. Press **Start**. You should see **Week**.
3. Read a shift offline. Turn off Wi Fi and mobile data, or turn on airplane mode with Wi Fi off. Look for **Offline**. Press **Add a shift**. Enter the first line below and press **Read shift**. Look for 9:00 AM and 5:30 PM and the **On this device** label. Press **Save**. On web, press **Back** after the saved shift opens. On Android, saving returns you to **Week**. Repeat with the other three lines. The app should ask to send nothing.
4. Check a pay stub while offline. On **Week**, press **Check a pay stub**, then **Paste**. Paste the stub below and press **Paste** again. You should see 32 regular hours and **On this device**. Press **Check pay stub**. The verdict should say **Paid 32 h. You logged 35.5 h. $52.50 short.** You should see no request to send.
5. Go online and turn on cloud help. From the verdict, return to **Week** and open **More**. Turn on **Cloud help** and press **Continue**. If eligible, answer the two questions with your own details and press **Continue**. **Cloud help** should be on. Return to **Week**.
6. Read a rule page. Open **Rules** and press **Add an official page**. Enter **Example source** and paste the practice page below. Press **Read page**. **What goes up** should show the page. Press **Send**. Under **Rules from your pages**, look for a **Pay stub** card with the quote **list hours on the pay stub** and the source **Example source**. Look for **In the cloud**.
7. Draft a note to payroll. Return to **Week**, open **Pay stubs**, and choose **Nov 2 to Nov 15**. Press **Write to payroll**, then **Write**. Read **What goes up** and press **Send**. Look for **In the cloud**, the subject **Hours for Nov 2 to Nov 15**, and a note that asks about the $52.50 gap. Leave the note as a draft.

## Practice shifts

```text
2026-11-02 09:00 to 17:30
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
