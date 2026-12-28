import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/rin_home_offer.dart';

/// Lo que Rin ofrece en el Inicio; null es «nada que mostrar».
final rinHomeOfferProvider = Provider<RinHomeOffer?>((ref) => null);
