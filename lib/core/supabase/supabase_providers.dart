import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Cliente Supabase. Nos testes é substituído com `overrideWithValue`.
final clienteSupabaseProvider = Provider<SupabaseClient>((ref) => Supabase.instance.client);

/// Eventos de autenticação (entrada, saída, renovação do token…).
final estadoAutenticacaoProvider = StreamProvider<AuthState>((ref) {
  return ref.watch(clienteSupabaseProvider).auth.onAuthStateChange;
});

/// Id do utilizador com sessão iniciada, ou null.
/// Só muda quando muda a pessoa (a renovação do token não o altera).
final utilizadorIdProvider = Provider<String?>((ref) {
  final cliente = ref.watch(clienteSupabaseProvider);
  final estado = ref.watch(estadoAutenticacaoProvider);
  if (estado.hasValue) return estado.value?.session?.user.id;
  return cliente.auth.currentUser?.id;
});
