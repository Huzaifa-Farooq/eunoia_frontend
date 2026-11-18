import 'package:flutter/material.dart';

/// Every colour in the app lives here. Screens and widgets use these names only.
/// Design: "Option D — Aurora layout + brand colours" (mockups/aurora-brand-ui).
class BrandColors {
  BrandColors._();

  // ── Brand ──────────────────────────────────────────────────────────────────
  static const navy = Color(0xFF0D2240);
  static const navySoft = Color(0xFF1A3A66);
  static const blue = Color(0xFF1B6EC2);
  static const blueBright = Color(0xFF3D8FE6);
  static const blueSoft = Color(0xFFE3EEFA);
  static const cyan = Color(0xFF19B8D6);

  // ── Surfaces & text ────────────────────────────────────────────────────────
  static const surface = Color(0xFFFFFFFF);
  static const onAccent = Color(0xFFFFFFFF);
  static const fill = Color(0xFFF8FBFF);
  static const grey = Color(0xFFD8E6F2);
  static const hint = Color(0xFF8BA3C0);
  static const textMuted = Color(0xFF5B7290);
  static const skeleton = Color(0xFFE4ECF5);
  static const transparent = Color(0x00000000);

  // ── Status ─────────────────────────────────────────────────────────────────
  static const error = Color(0xFFB00020);
  static const danger = Color(0xFFD32F2F);
  static const dangerSoft = Color(0xFFFDECEE);
  static const success = Color(0xFF1E9E6A);
  static const successSoft = Color(0xFFE5F6EE);
  static const warning = Color(0xFFB86E00);
  static const warningSoft = Color(0xFFFEF3E0);

  // ── Progress status (memories, events, reminders) ─────────────────────────
  static const statusCompleted = success;
  static const statusCompletedSoft = successSoft;
  static const statusInProgress = warning;
  static const statusInProgressSoft = warningSoft;
  static const statusNotStarted = textMuted;
  static const statusNotStartedSoft = catOtherSoft;
  static const statusMissed = danger;
  static const statusMissedSoft = dangerSoft;
  static const statusPending = blue;
  static const statusPendingSoft = blueSoft;
  static const reportBarTrack = skeleton;

  // ── Chat ───────────────────────────────────────────────────────────────────
  static const chatBackground = Color(0xFFF5F8FF);
  static const chatUserBubble = blueSoft;
  static const chatAgentBubble = Color(0xFFE6F1FB);
  static const chatInputBorder = Color(0xFFD0E4F5);
  static const chatRecording = danger;

  // ── Memory categories (text colour / soft background) ─────────────────────
  static const catWork = blue;
  static const catWorkSoft = blueSoft;
  static const catStudy = Color(0xFF7A4FD8);
  static const catStudySoft = Color(0xFFEFE8FC);
  static const catPersonal = Color(0xFFD9468C);
  static const catPersonalSoft = Color(0xFFFCE7F1);
  static const catFinance = success;
  static const catFinanceSoft = successSoft;
  static const catHealth = Color(0xFFE0702B);
  static const catHealthSoft = Color(0xFFFDEEE3);
  static const catSocial = cyan;
  static const catSocialSoft = Color(0xFFE0F6FA);
  static const catOther = textMuted;
  static const catOtherSoft = Color(0xFFEDF1F6);

  // ── Effects ────────────────────────────────────────────────────────────────
  static const haloA = blueBright;
  static const haloB = cyan;
  static const haloC = chatInputBorder;
  static const shadow = Color(0x140D2240); // navy at 8 %
  static const glow = Color(0x381B6EC2); // blue at 22 %
  static const scrim = Color(0x730D2240); // navy at 45 %
  static const spinTrack = Color(0x59FFFFFF); // white at 35 %
}
