#ifndef MAML_EXPR_EVAL_H
#define MAML_EXPR_EVAL_H

#ifdef __cplusplus
extern "C" {
#endif

/// Đánh giá biểu thức toán học / logic MAML an toàn (không bao giờ throw exception hay tràn stack).
/// Hỗ trợ: ?: , || , && , == , != , < , <= , > , >= , + , - , * , / , % , ! , và các hàm MAML chuẩn.
double maml_eval_expr(const char *expr, double defaultValue);

#ifdef __cplusplus
}
#endif

#endif /* MAML_EXPR_EVAL_H */
