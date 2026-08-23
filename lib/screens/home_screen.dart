import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:pedometer/pedometer.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/step_service.dart';
import '../widgets/info_card.dart';

enum TrackingState {
  checkingPermission,
  permissionDenied,
  permissionPermanentlyDenied,
  sensorUnavailable,
  tracking,
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final StepService stepService = StepService();

  StreamSubscription<StepCount>? stepSubscription;
  StreamSubscription<PedestrianStatus>? statusSubscription;

  Timer? inactivityTimer;

  TrackingState trackingState =
      TrackingState.checkingPermission;

  int steps = 0;
  int? initialSensorSteps;

  // Default daily goal
  int goal = 5000;

  String activityStatus = "Ready";

  @override
  void initState() {
    super.initState();

    _loadGoal();
    _initTracking();
  }

  // ============================================================
  // LOAD SAVED GOAL
  // ============================================================

  Future<void> _loadGoal() async {
    final preferences =
        await SharedPreferences.getInstance();

    final savedGoal =
        preferences.getInt('daily_step_goal');

    if (!mounted) return;

    setState(() {
      goal = savedGoal ?? 5000;
    });
  }

  // ============================================================
  // SAVE GOAL
  // ============================================================

  Future<void> _saveGoal(int newGoal) async {
    final preferences =
        await SharedPreferences.getInstance();

    await preferences.setInt(
      'daily_step_goal',
      newGoal,
    );

    if (!mounted) return;

    setState(() {
      goal = newGoal;
    });
  }

  // ============================================================
  // EDIT GOAL DIALOG
  // ============================================================

  Future<void> _showGoalDialog() async {
    final controller = TextEditingController(
      text: goal.toString(),
    );

    await showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          title: const Text(
            "Set Daily Step Goal",
            style: TextStyle(
              fontWeight: FontWeight.w800,
            ),
          ),
          content: StatefulBuilder(
            builder: (context, setDialogState) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment:
                    CrossAxisAlignment.start,
                children: [
                  Text(
                    "Choose your daily step target.",
                    style: TextStyle(
                      color: Colors.grey.shade600,
                      height: 1.4,
                    ),
                  ),

                  const SizedBox(height: 20),

                  TextField(
                    controller: controller,
                    keyboardType:
                        TextInputType.number,
                    decoration: InputDecoration(
                      labelText: "Daily steps",
                      hintText: "Example: 5000",
                      prefixIcon: const Icon(
                        Icons.directions_walk_rounded,
                      ),
                      border: OutlineInputBorder(
                        borderRadius:
                            BorderRadius.circular(14),
                      ),
                    ),
                  ),

                  const SizedBox(height: 20),

                  Text(
                    "Quick Goals",
                    style: TextStyle(
                      color: Colors.grey.shade700,
                      fontWeight: FontWeight.w700,
                    ),
                  ),

                  const SizedBox(height: 10),

                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _quickGoalButton(
                        1000,
                        controller,
                        setDialogState,
                      ),
                      _quickGoalButton(
                        3000,
                        controller,
                        setDialogState,
                      ),
                      _quickGoalButton(
                        5000,
                        controller,
                        setDialogState,
                      ),
                      _quickGoalButton(
                        10000,
                        controller,
                        setDialogState,
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext);
              },
              child: const Text("Cancel"),
            ),

            ElevatedButton(
              onPressed: () async {
                final value = int.tryParse(
                  controller.text.trim(),
                );

                if (value == null ||
                    value < 100 ||
                    value > 100000) {
                  ScaffoldMessenger.of(context)
                      .showSnackBar(
                    const SnackBar(
                      content: Text(
                        "Enter a goal between "
                        "100 and 100,000 steps.",
                      ),
                    ),
                  );
                  return;
                }

                await _saveGoal(value);

                if (dialogContext.mounted) {
                  Navigator.pop(dialogContext);
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor:
                    const Color(0xFF18A558),
                foregroundColor: Colors.white,
              ),
              child: const Text("Save"),
            ),
          ],
        );
      },
    );

    controller.dispose();
  }

  Widget _quickGoalButton(
    int value,
    TextEditingController controller,
    StateSetter setDialogState,
  ) {
    return OutlinedButton(
      onPressed: () {
        setDialogState(() {
          controller.text = value.toString();
        });
      },
      style: OutlinedButton.styleFrom(
        foregroundColor:
            const Color(0xFF18A558),
        side: const BorderSide(
          color: Color(0xFFBDE4CB),
        ),
        shape: RoundedRectangleBorder(
          borderRadius:
              BorderRadius.circular(12),
        ),
      ),
      child: Text(
        _formatNumber(value),
      ),
    );
  }

  // ============================================================
  // PERMISSION
  // ============================================================

  Future<void> _initTracking() async {
    if (mounted) {
      setState(() {
        trackingState =
            TrackingState.checkingPermission;
      });
    }

    final status =
        await stepService.permissionStatus();

    if (status == PermissionStatus.granted) {
      _startTracking();
      return;
    }

    final granted =
        await stepService.requestPermission();

    if (!mounted) return;

    if (granted) {
      _startTracking();
      return;
    }

    final permanentlyDenied =
        await stepService.isPermanentlyDenied();

    if (!mounted) return;

    setState(() {
      trackingState = permanentlyDenied
          ? TrackingState.permissionPermanentlyDenied
          : TrackingState.permissionDenied;
    });
  }

  // ============================================================
  // START REAL-TIME TRACKING
  // ============================================================

  void _startTracking() {
    if (!mounted) return;

    setState(() {
      trackingState =
          TrackingState.tracking;
      activityStatus = "Ready";
    });

    stepSubscription?.cancel();
    statusSubscription?.cancel();

    // ----------------------------------------------------------
    // REAL-TIME STEP COUNT
    // ----------------------------------------------------------

    stepSubscription =
        stepService.getStepCountStream().listen(
      (StepCount event) {
        if (!mounted) return;

        // First sensor reading becomes today's baseline.
        initialSensorSteps ??= event.steps;

        final currentSteps =
            event.steps - initialSensorSteps!;

        final safeSteps =
            currentSteps < 0 ? 0 : currentSteps;

        // IMPORTANT:
        // Compare with OLD steps BEFORE updating steps.
        final stepsIncreased =
            safeSteps > steps;

        setState(() {
          steps = safeSteps;

          // If actual step count increased,
          // user is considered active.
          if (stepsIncreased) {
            activityStatus = "Walking";
          }
        });

        // If no new step arrives for 8 seconds,
        // show stopped.
        _startInactivityTimer();
      },
      onError: (error) {
        if (!mounted) return;

        setState(() {
          trackingState =
              TrackingState.sensorUnavailable;
        });
      },
      cancelOnError: false,
    );

    // ----------------------------------------------------------
    // PEDESTRIAN STATUS
    // ----------------------------------------------------------

    statusSubscription =
        stepService
            .getPedestrianStatusStream()
            .listen(
      (PedestrianStatus event) {
        if (!mounted) return;

        final status =
            event.status.toLowerCase();

        // We accept walking immediately.
        if (status == "walking") {
          setState(() {
            activityStatus = "Walking";
          });

          _startInactivityTimer();
        }

        // We intentionally DON'T immediately show
        // "Stopped" here.
        //
        // Why?
        // Because sometimes the pedometer plugin can
        // report "stopped" while the actual step count
        // is still changing.
      },
      onError: (error) {
        if (!mounted) return;

        setState(() {
          activityStatus = "Ready";
        });
      },
      cancelOnError: false,
    );
  }

  // ============================================================
  // INACTIVITY TIMER
  // ============================================================

  void _startInactivityTimer() {
    inactivityTimer?.cancel();

    inactivityTimer = Timer(
      const Duration(seconds: 8),
      () {
        if (!mounted) return;

        setState(() {
          activityStatus = "Stopped";
        });
      },
    );
  }

  // ============================================================
  // CALCULATIONS
  // ============================================================

  double get calories {
    return steps * 0.04;
  }

  double get distance {
    return steps * 0.0008;
  }

  double get progress {
    if (goal <= 0) return 0;

    return (steps / goal).clamp(0.0, 1.0);
  }

  bool get goalCompleted {
    return steps >= goal;
  }

  bool get isWalking {
    return activityStatus.toLowerCase() ==
        "walking";
  }

  // ============================================================
  // DISPOSE
  // ============================================================

  @override
  void dispose() {
    stepSubscription?.cancel();
    statusSubscription?.cancel();
    inactivityTimer?.cancel();

    super.dispose();
  }

  // ============================================================
  // MAIN UI
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor:
          const Color(0xFFF5F7F6),

      body: SafeArea(
        child: CustomScrollView(
          physics:
              const BouncingScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: _buildHeader(),
            ),

            SliverToBoxAdapter(
              child: Padding(
                padding:
                    const EdgeInsets.fromLTRB(
                  18,
                  0,
                  18,
                  30,
                ),
                child: _buildBody(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // HEADER
  // ============================================================

  Widget _buildHeader() {
    return Padding(
      padding:
          const EdgeInsets.fromLTRB(
        20,
        18,
        20,
        18,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              children: [
                Text(
                  "FITNESS TRACKER",
                  style: TextStyle(
                    fontSize: 11,
                    letterSpacing: 1.5,
                    color:
                        Colors.grey.shade600,
                    fontWeight:
                        FontWeight.w700,
                  ),
                ),

                const SizedBox(height: 5),

                const Text(
                  "Track your movement",
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight:
                        FontWeight.w800,
                    color:
                        Color(0xFF202522),
                  ),
                ),

                const SizedBox(height: 3),

                Text(
                  "Your activity, updated in real time",
                  style: TextStyle(
                    fontSize: 13,
                    color:
                        Colors.grey.shade600,
                  ),
                ),
              ],
            ),
          ),

          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius:
                  BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black
                      .withValues(alpha: 0.04),
                  blurRadius: 12,
                ),
              ],
            ),
            child: const Icon(
              Icons
                  .directions_walk_rounded,
              color:
                  Color(0xFF18A558),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // BODY STATES
  // ============================================================

  Widget _buildBody() {
    switch (trackingState) {
      case TrackingState.checkingPermission:
        return const _StatusMessage(
          icon:
              Icons.hourglass_top_rounded,
          color: Colors.orange,
          title:
              "Setting up your tracker",
          message:
              "Checking activity sensor permission...",
        );

      case TrackingState.permissionDenied:
        return _PermissionCard(
          title:
              "Activity permission required",
          message:
              "Allow activity recognition so "
              "Fitness Tracker can count your "
              "steps in real time.",
          buttonText:
              "Allow Permission",
          onPressed: _initTracking,
        );

      case TrackingState
            .permissionPermanentlyDenied:
        return _PermissionCard(
          title: "Permission blocked",
          message:
              "Activity permission is currently "
              "blocked. Please enable it from "
              "your app settings.",
          buttonText: "Open Settings",
          onPressed: () async {
            await stepService.openSettings();
          },
        );

      case TrackingState.sensorUnavailable:
        return const _StatusMessage(
          icon:
              Icons.sensors_off_rounded,
          color: Colors.red,
          title:
              "Step sensor unavailable",
          message:
              "This device does not appear to "
              "provide a usable step-counter sensor.",
        );

      case TrackingState.tracking:
        return _buildDashboard();
    }
  }

  // ============================================================
  // DASHBOARD
  // ============================================================

  Widget _buildDashboard() {
    return Column(
      crossAxisAlignment:
          CrossAxisAlignment.start,
      children: [
        _buildLiveStatus(),

        const SizedBox(height: 14),

        _buildStepsCard(),

        const SizedBox(height: 16),

        _buildGoalCard(),

        const SizedBox(height: 20),

        const Text(
          "Today's Stats",
          style: TextStyle(
            fontSize: 20,
            fontWeight:
                FontWeight.w800,
            color:
                Color(0xFF202522),
          ),
        ),

        const SizedBox(height: 12),

        Row(
          children: [
            Expanded(
              child: InfoCard(
                title: "Calories",
                value:
                    "${calories.toStringAsFixed(1)} kcal",
                subtitle: "Estimated",
                icon:
                    Icons
                        .local_fire_department_rounded,
                color:
                    const Color(0xFFFF8A00),
              ),
            ),

            const SizedBox(width: 12),

            Expanded(
              child: InfoCard(
                title: "Distance",
                value:
                    "${distance.toStringAsFixed(2)} km",
                subtitle: "Estimated",
                icon:
                    Icons.route_rounded,
                color:
                    const Color(0xFF3977E8),
              ),
            ),
          ],
        ),

        const SizedBox(height: 16),

        _buildActivityCard(),
      ],
    );
  }

  // ============================================================
  // LIVE STATUS
  // ============================================================

  Widget _buildLiveStatus() {
    final active = isWalking;

    return Container(
      padding:
          const EdgeInsets.symmetric(
        horizontal: 15,
        vertical: 11,
      ),
      decoration: BoxDecoration(
        color: active
            ? const Color(0xFFE9F8EF)
            : const Color(0xFFF0F2F1),
        borderRadius:
            BorderRadius.circular(16),
        border: Border.all(
          color: active
              ? const Color(0xFFC8EBD5)
              : const Color(0xFFE0E4E2),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration:
                BoxDecoration(
              shape: BoxShape.circle,
              color: active
                  ? const Color(
                      0xFF18A558)
                  : Colors.grey,
            ),
          ),

          const SizedBox(width: 9),

          Text(
            active
                ? "Tracking Live"
                : "Tracker Ready",
            style: TextStyle(
              fontWeight:
                  FontWeight.w700,
              color: active
                  ? const Color(
                      0xFF158A4A)
                  : Colors.grey.shade700,
            ),
          ),

          const Spacer(),

          Icon(
            active
                ? Icons
                    .directions_walk_rounded
                : Icons
                    .pause_circle_outline_rounded,
            size: 20,
            color: active
                ? const Color(
                    0xFF18A558)
                : Colors.grey.shade600,
          ),
        ],
      ),
    );
  }

  // ============================================================
  // STEPS CARD
  // ============================================================

  Widget _buildStepsCard() {
    final percentage =
        (progress * 100).toInt();

    return Container(
      width: double.infinity,
      padding:
          const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient:
            const LinearGradient(
          colors: [
            Color(0xFF0F9D58),
            Color(0xFF36B96F),
          ],
          begin:
              Alignment.topLeft,
          end:
              Alignment.bottomRight,
        ),
        borderRadius:
            BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color:
                const Color(0xFF18A558)
                    .withValues(
              alpha: 0.25,
            ),
            blurRadius: 25,
            offset:
                const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              const Text(
                "Today's Progress",
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight:
                      FontWeight.w700,
                ),
              ),

              const Spacer(),

              Container(
                padding:
                    const EdgeInsets
                        .symmetric(
                  horizontal: 11,
                  vertical: 6,
                ),
                decoration:
                    BoxDecoration(
                  color: Colors.white
                      .withValues(
                    alpha: 0.15,
                  ),
                  borderRadius:
                      BorderRadius.circular(
                          12),
                ),
                child: const Text(
                  "LIVE",
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight:
                        FontWeight.bold,
                    letterSpacing: 1,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 18),

          SizedBox(
            width: 205,
            height: 205,
            child: Stack(
              alignment:
                  Alignment.center,
              children: [
                CustomPaint(
                  size:
                      const Size(
                    205,
                    205,
                  ),
                  painter:
                      _ProfessionalRingPainter(
                    progress:
                        progress,
                  ),
                ),

                Column(
                  mainAxisSize:
                      MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons
                          .directions_walk_rounded,
                      color:
                          Colors.white,
                      size: 31,
                    ),

                    const SizedBox(
                      height: 6,
                    ),

                    Text(
                      _formatNumber(
                        steps,
                      ),
                      style:
                          const TextStyle(
                        color:
                            Colors.white,
                        fontSize: 40,
                        fontWeight:
                            FontWeight.w900,
                      ),
                    ),

                    const Text(
                      "steps",
                      style:
                          TextStyle(
                        color:
                            Colors.white70,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 8),

          Text(
            "$percentage% of your daily goal",
            style: const TextStyle(
              color: Colors.white,
              fontWeight:
                  FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // GOAL CARD
  // ============================================================

  Widget _buildGoalCard() {
    final percentage =
        (progress * 100).toInt();

    return Container(
      padding:
          const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius:
            BorderRadius.circular(22),
        border: Border.all(
          color:
              Colors.grey.shade100,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black
                .withValues(
              alpha: 0.035,
            ),
            blurRadius: 16,
            offset:
                const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration:
                    BoxDecoration(
                  color:
                      const Color(
                          0xFFE9F8EF),
                  borderRadius:
                      BorderRadius.circular(
                          14),
                ),
                child: const Icon(
                  Icons.flag_rounded,
                  color:
                      Color(0xFF18A558),
                ),
              ),

              const SizedBox(
                width: 12,
              ),

              Expanded(
                child: Column(
                  crossAxisAlignment:
                      CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "Daily Goal",
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight:
                            FontWeight.w800,
                      ),
                    ),

                    const SizedBox(
                      height: 2,
                    ),

                    Text(
                      "${_formatNumber(goal)} steps",
                      style: TextStyle(
                        color: Colors
                            .grey.shade600,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),

              OutlinedButton.icon(
                onPressed:
                    _showGoalDialog,
                icon: const Icon(
                  Icons.edit_rounded,
                  size: 16,
                ),
                label:
                    const Text("Edit"),
                style: OutlinedButton
                    .styleFrom(
                  foregroundColor:
                      const Color(
                          0xFF18A558),
                  side:
                      const BorderSide(
                    color:
                        Color(0xFFBDE4CB),
                  ),
                  shape:
                      RoundedRectangleBorder(
                    borderRadius:
                        BorderRadius.circular(
                            12),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          ClipRRect(
            borderRadius:
                BorderRadius.circular(
                    20),
            child:
                LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              backgroundColor:
                  const Color(
                      0xFFE8EDEA),
              valueColor:
                  const AlwaysStoppedAnimation<
                      Color>(
                Color(0xFF18A558),
              ),
            ),
          ),

          const SizedBox(height: 9),

          Row(
            children: [
              Text(
                _formatNumber(
                  steps,
                ),
                style:
                    const TextStyle(
                  fontWeight:
                      FontWeight.w800,
                ),
              ),

              Text(
                " / ${_formatNumber(goal)}",
                style: TextStyle(
                  color:
                      Colors.grey.shade600,
                ),
              ),

              const Spacer(),

              Text(
                "$percentage%",
                style:
                    const TextStyle(
                  color:
                      Color(0xFF18A558),
                  fontWeight:
                      FontWeight.w800,
                ),
              ),
            ],
          ),

          if (goalCompleted) ...[
            const SizedBox(
              height: 12,
            ),

            Container(
              width: double.infinity,
              padding:
                  const EdgeInsets.all(
                11,
              ),
              decoration:
                  BoxDecoration(
                color:
                    const Color(
                        0xFFE9F8EF),
                borderRadius:
                    BorderRadius.circular(
                        12),
              ),
              child: const Row(
                mainAxisAlignment:
                    MainAxisAlignment
                        .center,
                children: [
                  Icon(
                    Icons
                        .emoji_events_rounded,
                    size: 18,
                    color:
                        Color(0xFF18A558),
                  ),

                  SizedBox(
                    width: 7,
                  ),

                  Text(
                    "Daily goal completed! 🎉",
                    style: TextStyle(
                      color:
                          Color(0xFF158A4A),
                      fontWeight:
                          FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ============================================================
  // ACTIVITY CARD
  // ============================================================

  Widget _buildActivityCard() {
    return Container(
      padding:
          const EdgeInsets.all(19),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius:
            BorderRadius.circular(22),
        border: Border.all(
          color:
              Colors.grey.shade100,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration:
                BoxDecoration(
              color: isWalking
                  ? const Color(
                      0xFFE7F7ED)
                  : const Color(
                      0xFFF0F2F1),
              borderRadius:
                  BorderRadius.circular(
                      16),
            ),
            child: Icon(
              isWalking
                  ? Icons
                      .directions_walk_rounded
                  : Icons
                      .accessibility_new_rounded,
              color: isWalking
                  ? const Color(
                      0xFF18A558)
                  : Colors.grey.shade600,
              size: 27,
            ),
          ),

          const SizedBox(
            width: 14,
          ),

          Expanded(
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment
                      .start,
              children: [
                Text(
                  "Current Activity",
                  style: TextStyle(
                    fontSize: 12,
                    color:
                        Colors.grey.shade500,
                  ),
                ),

                const SizedBox(
                  height: 4,
                ),

                Text(
                  _capitalize(
                    activityStatus,
                  ),
                  style:
                      const TextStyle(
                    fontSize: 17,
                    fontWeight:
                        FontWeight.w800,
                    color:
                        Color(0xFF202522),
                  ),
                ),
              ],
            ),
          ),

          if (isWalking)
            Container(
              padding:
                  const EdgeInsets
                      .symmetric(
                horizontal: 10,
                vertical: 7,
              ),
              decoration:
                  BoxDecoration(
                color:
                    const Color(
                        0xFFE8F7EE),
                borderRadius:
                    BorderRadius.circular(
                        12),
              ),
              child: const Text(
                "ACTIVE",
                style: TextStyle(
                  color:
                      Color(0xFF168A4A),
                  fontSize: 10,
                  fontWeight:
                      FontWeight.w800,
                  letterSpacing: 0.6,
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ============================================================
  // HELPERS
  // ============================================================

  String _formatNumber(int number) {
    return number.toString().replaceAllMapped(
      RegExp(
        r'(\d)(?=(\d{3})+(?!\d))',
      ),
      (Match match) =>
          '${match.group(1)},',
    );
  }

  String _capitalize(String text) {
    if (text.isEmpty) return text;

    return text[0].toUpperCase() +
        text.substring(1);
  }
}

// ============================================================
// PROFESSIONAL PROGRESS RING
// ============================================================

class _ProfessionalRingPainter
    extends CustomPainter {
  final double progress;

  _ProfessionalRingPainter({
    required this.progress,
  });

  @override
  void paint(
    Canvas canvas,
    Size size,
  ) {
    final center = Offset(
      size.width / 2,
      size.height / 2,
    );

    final radius =
        math.min(
          size.width,
          size.height,
        ) /
            2 -
        12;

    final backgroundPaint = Paint()
      ..color = Colors.white
          .withValues(
        alpha: 0.18,
      )
      ..style =
          PaintingStyle.stroke
      ..strokeWidth = 13;

    final progressPaint = Paint()
      ..color = Colors.white
      ..style =
          PaintingStyle.stroke
      ..strokeWidth = 13
      ..strokeCap =
          StrokeCap.round;

    canvas.drawCircle(
      center,
      radius,
      backgroundPaint,
    );

    final sweepAngle =
        2 * math.pi * progress;

    canvas.drawArc(
      Rect.fromCircle(
        center: center,
        radius: radius,
      ),
      -math.pi / 2,
      sweepAngle,
      false,
      progressPaint,
    );
  }

  @override
  bool shouldRepaint(
    covariant
        _ProfessionalRingPainter
            oldDelegate,
  ) {
    return oldDelegate.progress !=
        progress;
  }
}

// ============================================================
// STATUS MESSAGE
// ============================================================

class _StatusMessage
    extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String message;

  const _StatusMessage({
    required this.icon,
    required this.color,
    required this.title,
    required this.message,
  });

  @override
  Widget build(
    BuildContext context,
  ) {
    return Container(
      width: double.infinity,
      padding:
          const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius:
            BorderRadius.circular(24),
      ),
      child: Column(
        children: [
          Container(
            width: 70,
            height: 70,
            decoration:
                BoxDecoration(
              color:
                  color.withValues(
                alpha: 0.10,
              ),
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              size: 34,
              color: color,
            ),
          ),

          const SizedBox(
            height: 18,
          ),

          Text(
            title,
            style:
                const TextStyle(
              fontSize: 19,
              fontWeight:
                  FontWeight.w800,
            ),
            textAlign:
                TextAlign.center,
          ),

          const SizedBox(
            height: 8,
          ),

          Text(
            message,
            style: TextStyle(
              color:
                  Colors.grey.shade600,
              height: 1.5,
            ),
            textAlign:
                TextAlign.center,
          ),
        ],
      ),
    );
  }
}

// ============================================================
// PERMISSION CARD
// ============================================================

class _PermissionCard
    extends StatelessWidget {
  final String title;
  final String message;
  final String buttonText;
  final VoidCallback onPressed;

  const _PermissionCard({
    required this.title,
    required this.message,
    required this.buttonText,
    required this.onPressed,
  });

  @override
  Widget build(
    BuildContext context,
  ) {
    return Container(
      width: double.infinity,
      padding:
          const EdgeInsets.all(26),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius:
            BorderRadius.circular(24),
      ),
      child: Column(
        children: [
          Container(
            width: 70,
            height: 70,
            decoration:
                const BoxDecoration(
              color:
                  Color(0xFFFFF3E0),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.sensors_rounded,
              size: 34,
              color:
                  Color(0xFFFF8A00),
            ),
          ),

          const SizedBox(
            height: 18,
          ),

          Text(
            title,
            style:
                const TextStyle(
              fontSize: 19,
              fontWeight:
                  FontWeight.w800,
            ),
            textAlign:
                TextAlign.center,
          ),

          const SizedBox(
            height: 9,
          ),

          Text(
            message,
            style: TextStyle(
              color:
                  Colors.grey.shade600,
              height: 1.5,
            ),
            textAlign:
                TextAlign.center,
          ),

          const SizedBox(
            height: 22,
          ),

          SizedBox(
            width: double.infinity,
            height: 50,
            child:
                ElevatedButton.icon(
              onPressed: onPressed,
              icon: const Icon(
                Icons
                    .check_circle_outline_rounded,
              ),
              label:
                  Text(buttonText),
              style:
                  ElevatedButton.styleFrom(
                backgroundColor:
                    const Color(
                        0xFF18A558),
                foregroundColor:
                    Colors.white,
                elevation: 0,
                shape:
                    RoundedRectangleBorder(
                  borderRadius:
                      BorderRadius.circular(
                          15),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}