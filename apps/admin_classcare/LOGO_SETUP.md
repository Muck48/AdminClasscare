# 🎨 ClassCare Logo Integration Guide

## ✅ สิ่งที่ทำไปแล้ว

โปรเจคได้ปรับปรุงสำหรับใช้งาน Logo ใหม่ของ ClassCare แล้ว ดังนี้:

### 📝 Changes Made:
1. **pubspec.yaml** - เปิดใช้งาน assets folder
2. **admin_login.dart** - แทนที่ Shield Icon ด้วย Logo ในหน้า Login
3. **admin_dashboard.dart** - แทนที่ Shield Icon ด้วย Logo ในเมนูด้านข้าง

---

## 🚀 ขั้นตอนการติดตั้ง

### Step 1: สร้างโฟลเดอร์ Assets
```bash
mkdir -p assets/images
```

### Step 2: บันทึก Logo ไฟล์
- **ชื่อไฟล์:** `classcare_logo.png`
- **ที่อยู่:** `assets/images/classcare_logo.png`
- **ขนาดแนะนำ:** 256x256px หรือมากกว่า (รูปสี่เหลี่ยมจัตุรัส)

> **หมายเหตุ:** คุณจะต้องบันทึกไฟล์ Logo ที่มีการให้มาเป็น PNG หรือ SVG ไปยังตำแหน่ง `assets/images/classcare_logo.png`

---

## 📍 สถานที่ใช้งาน Logo

### 1. **Login Page** (`lib/admin/admin_login.dart`)
   - ตำแหน่ง: ด้านซ้ายของหน้า login
   - ขนาด: 100x100 pixels
   - fallback: Shield icon (ถ้า logo ไม่พบ)

### 2. **Dashboard Sidebar** (`lib/admin/admin_dashboard.dart`)
   - ตำแหน่ง: ด้านบนของเมนูด้านข้าง
   - ขนาด: 80x80 pixels
   - fallback: Shield icon (ถ้า logo ไม่พบ)

---

## 🔧 การตั้งค่า

### Option A: ถ้าคุณ clone/pull โปรเจค
```bash
# Navigate to project
cd c:\Users\User\classcare\apps\admin_classcare

# บันทึก logo ไปยัง assets/images/classcare_logo.png

# รัน app
flutter pub get
flutter run
```

### Option B: หากต้องการเปลี่ยนชื่อไฟล์
แก้ไข path ใน 2 ไฟล์:
- `lib/admin/admin_login.dart` - บรรทัด: `'assets/images/classcare_logo.png'`
- `lib/admin/admin_dashboard.dart` - บรรทัด: `'assets/images/classcare_logo.png'`

ตัวอย่าง:
```dart
Image.asset(
  'assets/images/your_logo_name.png',  // เปลี่ยนชื่อที่นี่
  height: 100,
  fit: BoxFit.contain,
)
```

---

## ✨ ลักษณะของ Logo ที่สมบูรณ์

### สี:
- 🟡 ทอง (Gold) - มือด้านซ้าย
- 🔴 แดง (Red) - มือด้านขวา
- 🌟 ดาว (Star) - ตรงกลาง

### องค์ประกอบ:
- ❤️ มือ 2 ข้าง
- 📚 หนังสือ (Education symbol)
- ✏️ ดินสอ (Learning symbol)
- ⭐ ดาวแพร่ประสีย (Bright future)

---

## 📱 Responsive Design

Logo จะปรับขนาดตามหน้าจออัตโนมัติ:
- **Desktop:** 100x100px (Login), 80x80px (Dashboard)
- **Tablet/Mobile:** ยังคงขนาดเดิม (ปรับผ่าน parent container)

---

## ⚙️ Fallback Behavior

ถ้าไฟล์ logo ไม่พบหรือมีปัญหา:
- App จะแสดง Shield Icon แทน
- ไม่มีข้อผิดพลาดหรือ crash
- ฟังก์ชันการทำงานยังคงปกติ

---

## 🎯 Next Steps

1. ✅ บันทึก logo ไปยัง `assets/images/classcare_logo.png`
2. ✅ รัน `flutter pub get` (ถ้า pubspec.yaml มีการเปลี่ยนแปลง)
3. ✅ รัน `flutter run` หรือ rebuild
4. ✅ ตรวจสอบ Logo แสดงในหน้า Login และ Dashboard

---

## 🆘 Troubleshooting

### Logo ไม่แสดง?
- ✓ ตรวจสอบเส้นทางไฟล์: `assets/images/classcare_logo.png`
- ✓ ตรวจสอบชื่อไฟล์เป็นตัวเล็กตัวใหญ่ (case-sensitive)
- ✓ รัน `flutter clean && flutter pub get && flutter run`

### ไฟล์สูญหายหลังจาก pull?
- ✓ Git ไม่ติดตาม binary files โดยค่าเริ่มต้น
- ✓ โปรดบันทึก logo ใหม่ตามขั้นตอนข้างต้น

---

**ขอบคุณที่ใช้งาน ClassCare Admin Portal! 🎉**
