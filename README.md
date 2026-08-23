# 🏃‍♂️ Fitness Tracker

**PKCERT Mobile App Development Internship Project**

A modern, real-time Fitness Tracker mobile application built to track daily physical activity, step counts, estimated calorie burn, distance covered, and customizable daily targets.

---

## 🌟 Features

* **Real-time Step Tracking:** Live counting of total steps taken throughout the day.
* **Activity Recognition:** Automatically detects and displays activity states (*Stopped*, *Walking*).
* **Custom Goal Setting:** Customize personal step targets with quick presets (1,000 to 10,000 steps).
* **Calorie & Distance Estimation:** Accurate live estimates of calories burned (kcal) and total distance covered (km).
* **Progress Tracking:** Interactive circular and linear progress indicators.

---

### 1. Home / Ready State (`home.png`)

<p align="center">
  <img src="screenshots/home.png" width="300" alt="Home Screen"/>
</p>

* **Description:** 
  This is the primary dashboard displayed when the user opens the application. It features a modern green circular progress bar showing the live step counter (0 steps initially) and completion percentage. It also displays the current daily target (1,000 steps) and an active status badge indicating that the tracking engine is ready.

---

### 2. Stopped / Idle State (`stopped.png`)

<p align="center">
  <img src="screenshots/stopped.jpg" width="300" alt="Stopped State"/>
</p>

* **Description:** 
  This screen presents detailed activity statistics when the user is stationary or sitting. It highlights key health metrics including estimated calories burned (`0.0 kcal`), estimated distance covered (`0.00 km`), and clearly updates the "Current Activity" status section to **Stopped**.

---

### 3. Edit Daily Goal (`edit.png`)

<p align="center">
  <img src="screenshots/edit.jpg" width="300" alt="Edit Daily Goal"/>
</p>

* **Description:** 
  An interactive dialog overlay that allows users to customize their daily targets. Users can type a custom step count (e.g., `3000 steps`) into the input field or select from quick preset buttons (`1,000`, `3,000`, `5,000`, `10,000`). Clicking **Save** updates all progress calculations instantly.

---

### 4. Active Walking State (`walking.png`)

<p align="center">
  <img src="screenshots/walking.jpg" width="300" alt="Walking State"/>
</p>

* **Description:** 
  The live tracking view while the user is actively walking. The step count updates dynamically in real-time (`168 steps` / `5% of daily goal`), the circular ring animates, estimated metrics update (`6.7 kcal` burned and `0.13 km` covered), and the activity card marks the user state as **Walking** with a highlighted **ACTIVE** badge.

---

