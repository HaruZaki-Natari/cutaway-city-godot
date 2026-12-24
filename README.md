# Cutaway City (Godot 4.4.1 — 3D Open World)

เกมแนว **Open World 3D มุมมอง 3/4** ได้แรงบันดาลใจจาก Sugma Games / Streets of Rogue 2 (สร้างสรรค์ใหม่ทั้งหมด ไม่ใช้ asset หรือชื่อการค้าของเกมต้นฉบับ) พัฒนาแบบ **ค่อย ๆ ไปทีละขั้น** เริ่มจาก **ตัวแมพก่อน** เพื่อให้พื้นฐานเสถียรบนมือถือก่อนเพิ่มระบบเกม

## Stage 1 (ตอนนี้): ตัวแมพ 3D + เดินทดสอบ
- เมืองสุ่มแบบ Open World โหลดเป็น chunk รอบตัวผู้เล่น (เดินต่อเนื่องได้ ไม่มีขอบเขตตายตัว)
- ถนน ทางเท้า ทางม้าลาย เสาไฟพร้อมแสงarea ต้นไม้ รถจอด อาคารหลายสีหลายชั้น
- **Cutaway**: เดินเข้าตึกแล้วหลังคา + ผนังด้านหน้าจางลง เห็นภายใน
- ตัวละคร low-poly เดินได้ + Virtual Joystick (หรือ WASD บน PC) + กล้องตาม
- มุมข้างบนแสดง FPS / พิกัด chunk / จำนวน chunk ที่โหลด เพื่อเช็กเสถียรบนเครื่องจริง

**ยังไม่มี** NPC, ภารกิจ, การต่อสู้, ระบบเซฟ — จะเพิ่มทีละขั้นหลังแมพติดมือถือลื่นแล้ว

## โหลด APK ติดตั้งทดสอบ
- โหลดตรง ๆ: [CutawayCity-map-debug.apk (v0.1.0-map, ~27 MB)](https://github.com/HaruZaki-Natari/cutaway-city-godot/releases/download/v0.1.0-map/CutawayCity-map-debug.apk)
- หรือเข้าแท็บ **Releases** ของ repo → `v0.1.0-map`

ติดตั้งบนมือถือ Android (อนุญาต "ติดตั้งจากแหล่งที่ไม่รู้จัก" เมื่อระบบถาม)

APK นี้เซ็นด้วย debug keystore **เหมาะสำหรับทดสอบ** ยังใช้ส่ง Play Store ไม่ได้ (จะต้องสร้าง release keystore ของตัวเองและเก็บเป็น GitHub Secrets ก่อน)

## Build เองผ่าน GitHub Actions
ทุกครั้งที่ push ขึ้น branch นี้ GitHub Actions (`Build Godot 4 Android APK`) จะ:
1. โหลด Godot 4.4.1-stable + export templates
2. ตั้งค่า Android SDK 35 / JDK 17 บน `ubuntu-latest`
3. ตรวจImportโปรเจกต์ (fail ทันทีถ้า GDScript มี parse error)
4. Export `CutawayCity-map-debug.apk` → อัปโหลด artifact + ปล่อยเป็น GitHub Release

## เปิดโปรเจกต์ใน Godot Editor
ใช้ **Godot 4.4.1-stable** (Standard, ไม่ใช่ .NET) เปิด `project.godot` แล้วกด F5

## แผนถัดไป (ทีละขั้น)
1. ✅ Stage 1 — แมพ 3D Open World + เดินทดสอบ + ท่อ APK
2. ปรับแต่งภาพ/แสง + ทดสอบ FPS บนมือถือจริง (ปรับ shadow / fog / ระยะโหลด chunk)
3. เพิ่ม NPC พื้นฐาน + การโต้ตอบประตู/สิ่งของ
4. เพิ่มระบบภารกิจ / faction / Heat + อาวุธพื้นฐาน
5. ทำ release keystore ของตัวเอง + เซ็น APK แบบ Release
