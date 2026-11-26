# Honeywell PC41E-D — Windows setup

Label printer setup for Bosta and Shopify shipping labels (4×6 in).

## Shop PC: print labels sent from anywhere

Use this on the PC that stays at the shop (IdeaPad Duet). It doesn't need the Honeywell driver.

1. On this page click the green **Code** button → **Download ZIP**.
2. Open the ZIP → **Extract all**.
3. Plug the printer into the PC by USB and turn it on. The Duet needs a **USB-C to USB-A adapter**.
4. Open the **shop-pc** folder and double-click **INSTALL.bat**.
   If Windows says "Windows protected your PC", click **More info → Run anyway**. Click **Yes** when it asks for permission.
5. Type the print website link and the password when it asks.
6. Done. Keep the PC **on the charger**, on the **shop Wi-Fi**, with the printer **plugged in**.

Labels you send on the print website now print at the shop. It starts by itself every time the PC turns on.
A **Hawary Printer** window opens by itself when someone logs in. It shows if the website and printer are connected and the last labels printed. To open it anytime, double-click **Hawary Printer** on the desktop (or **OPEN PRINTER.bat**). Closing the window does not stop printing.
To remove it: double-click **UNINSTALL.bat**.

---

## Normal printing from this PC (needs the Honeywell driver)

### 1. Get the driver
- If a file is listed under **Releases** (right side of this page), download it.
- If not, download it from the official page: open
  **https://www.bartendersoftware.com/resources/printer-drivers/honeywell/honeywell-pc41e-d-203-dpi-dp**,
  type your name and email, then click **Download latest version**.

### 2. Install
1. Plug the printer in by USB and turn it on.
2. Open the downloaded file and click **Yes**.
3. Choose **Install printer drivers** → **USB** → **Honeywell PC41E-D (203 dpi) - DP** → **Finish**.

### 3. Set the label size
Settings → Bluetooth & devices → Printers & scanners → **Honeywell PC41E-D** → Printing preferences:
**Width 4 in (101.6 mm), Height 6 in (152.4 mm)** → OK.

### 4. Print
Open the Bosta or Shopify label PDF → **Ctrl+P** → choose **Honeywell PC41E-D** → Scale: **Fit** → Print.

If a label comes out shifted or across two labels, hold the printer's **FEED** button until it feeds a few labels, then try again.
