import 'score_models.dart';
import 'weixin_credit_client.dart';

class AcademicCreditSummary {
  const AcademicCreditSummary({required this.requirements, this.secondary});
  final List<CreditRequirement> requirements;
  final SecondaryCreditSummary? secondary;
}
