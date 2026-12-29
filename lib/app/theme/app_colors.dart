import 'package:material_ui/material_ui.dart';

/// Paleta "Caderno & Caneta Bic" — identidade visual do Gabarito IA.
/// Fria, editorial e precisa: sulfite A4, pauta fina e tinta esferográfica azul.
class AppColors {
  const AppColors._();

  // Superfícies de papel e prancheta
  static const Color papel = Color(0xFFF8F9FB);
  static const Color prancheta = Color(0xFFEEF1F6);
  static const Color folha = Color(0xFFFFFFFF);
  static const Color borda = Color(0xFFD8DEE8);
  static const Color bordaForte = Color(0xFFB8C2D1);

  // Tintas tipográficas (nunca #0B0B0B / #111)
  static const Color tinta = Color(0xFF101828);
  static const Color grafite = Color(0xFF526071);
  static const Color grafiteSuave = Color(0xFF6B7785);

  // Caneta azul — ação primária
  static const Color azulBic = Color(0xFF1A4BD6);
  static const Color azulBicEscuro = Color(0xFF1339A8);
  static const Color azulBicFundo = Color(0xFFEBF0FC);

  // Semântica estrita de correção (nunca decorativa)
  static const Color verdeAcerto = Color(0xFF13795B);
  static const Color verdeFundo = Color(0xFFE8F5F0);
  static const Color vermelhoErro = Color(0xFFC62828);
  static const Color vermelhoFundo = Color(0xFFFCECEC);
  static const Color ambarAtencao = Color(0xFFB45309);
  static const Color ambarFundo = Color(0xFFFEF3E2);

  // Modo escuro coerente (prancheta noturna)
  static const Color papelEscuro = Color(0xFF121822);
  static const Color folhaEscura = Color(0xFF1A2230);
  static const Color bordaEscura = Color(0xFF2B3648);
  static const Color textoEscuro = Color(0xFFEDF1F7);
  static const Color grafiteEscuro = Color(0xFF9AA8BC);
  static const Color azulBicClaro = Color(0xFF6D93F8);
}
