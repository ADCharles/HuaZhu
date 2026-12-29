import 'arrangement_models.dart';
import 'jwxt_evaluation_client.dart';

class LocalEvaluation implements JwxtEvaluationClient {
  LocalEvaluation(this._student, List<RegistrationRecord> registrations)
    : _tasks = [
        for (final row in registrations)
          EvaluationTask(
            id: row.courseCode,
            term: row.term,
            course: row.courseName,
            teacher: row.teacher,
            courseType: row.courseType,
            evaluationType: '课程评教',
            markType: 'course',
            formStudentId: _student,
          ),
      ];

  static const _form = EvaluationForm([
    EvaluationItem('goals', '教学内容', '教学目标明确，重点突出', 20),
    EvaluationItem('examples', '教学内容', '结合实例讲解课程知识', 20),
    EvaluationItem('progress', '课堂教学', '课堂节奏合理，讲解清晰', 20),
    EvaluationItem('discussion', '课堂教学', '鼓励参与讨论，及时回应问题', 20),
    EvaluationItem('practice', '学习反馈', '练习有助于巩固所学内容', 10),
    EvaluationItem('feedback', '学习反馈', '作业反馈清晰，便于改进', 10),
  ]);

  final String _student;
  final List<EvaluationTask> _tasks;
  static final _answers =
      <
        (String, String, String),
        ({num score, List<EvaluationMark> marks, String comment})
      >{};

  (String, String, String) _key(EvaluationTask task) =>
      (_student, task.term, task.id);

  void _check(String studentId, EvaluationTask task) {
    if (studentId != _student ||
        task.formStudentId != _student ||
        !_tasks.any((row) => row.term == task.term && row.id == task.id)) {
      throw StateError('未找到这门课程');
    }
  }

  @override
  Future<List<EvaluationTask>> loadTasks(String studentId) async {
    if (studentId != _student) return const [];
    return [
      for (final task in _tasks)
        if (_answers[_key(task)] case final answer?)
          task.withSubmittedScore(answer.score)
        else
          task,
    ];
  }

  @override
  Future<EvaluationForm> loadForm(String studentId, EvaluationTask task) async {
    _check(studentId, task);
    return _form;
  }

  @override
  Future<void> submit(
    String studentId,
    EvaluationTask task,
    EvaluationForm form,
    List<EvaluationMark> marks,
    String comment,
  ) async {
    _check(studentId, task);
    if (_answers.containsKey(_key(task))) throw StateError('这门课程已完成评教');
    if (form != _form ||
        marks.length != _form.items.length ||
        marks.toSet().length < 2 ||
        _form.total(marks) < 60) {
      throw StateError('请检查评分项目');
    }
    _answers[_key(task)] = (
      score: _form.total(marks),
      marks: List.unmodifiable(marks),
      comment: comment,
    );
  }
}
