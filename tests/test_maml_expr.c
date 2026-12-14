#include "../Source/MAMLExprEval.h"
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int gFailures = 0;

static void check_expr(const char *expr, double defVal, double expected, const char *label) {
    double got = maml_eval_expr(expr, defVal);
    if (fabs(got - expected) > 1e-5) {
        fprintf(stderr, "[FAIL] %s: expr='%s' expected=%.6f got=%.6f\n", label, expr ? expr : "(null)", expected, got);
        gFailures++;
    } else {
        printf("[PASS] %s => %.4f\n", label, got);
    }
}

int main(void) {
    // 1. Toán học cơ bản & thứ tự ưu tiên
    check_expr("2 + 3 * 4", -1, 14.0, "precedence_mul_add");
    check_expr("(2 + 3) * 4", -1, 20.0, "parentheses");
    check_expr("1080 / 2 - 50", -1, 490.0, "screen_center_offset");
    check_expr("23 % 10", -1, 3.0, "modulo");
    check_expr("-15 + 20", -1, 5.0, "unary_minus");

    // 2. An toàn chia cho 0
    check_expr("100 / 0", -1, 0.0, "div_zero_safe");
    check_expr("100 % 0", -1, 0.0, "mod_zero_safe");

    // 3. Toán tử so sánh, logic và ternary (?:)
    check_expr("12 >= 12", -1, 1.0, "ge_true");
    check_expr("11 >= 12", -1, 0.0, "ge_false");
    check_expr("5 == 5 && 3 != 4", -1, 1.0, "and_eq_ne");
    check_expr("0 || (1 && 1)", -1, 1.0, "or_and");
    check_expr("!0", -1, 1.0, "logical_not_zero");
    check_expr("1 ? 42 : 99", -1, 42.0, "ternary_true");
    check_expr("0 ? 42 : 99", -1, 99.0, "ternary_false");

    // 4. Các hàm MAML phổ biến trong theme Xiaomi thực tế
    check_expr("int(23 / 10)", -1, 2.0, "maml_int");
    check_expr("digit(23, 2)", -1, 2.0, "maml_digit_tens");
    check_expr("digit(23, 1)", -1, 3.0, "maml_digit_ones");
    check_expr("ifelse(0, 10, 1, 20, 30)", -1, 20.0, "maml_multi_ifelse");
    check_expr("ifelse(0, 10, 0, 20, 30)", -1, 30.0, "maml_multi_ifelse_default");
    check_expr("clamp(150, 0, 100)", -1, 100.0, "maml_clamp");
    check_expr("min(50, max(10, 35))", -1, 35.0, "maml_min_max");
    check_expr("eq(1, 1) && gt(5, 2) && lt(1, 3)", -1, 1.0, "maml_cmp_funcs");
    check_expr("true", -1, 1.0, "literal_true");
    check_expr("false", -1, 0.0, "literal_false");
    check_expr("540 + #unlocker.move_x", -1, 540.0, "undefined_maml_var_defaults_zero");
    check_expr("255 - #missing_var * 10", -1, 255.0, "undefined_maml_var_in_math");

    // 5. Phòng chống crash do biểu thức rỗng, lỗi cú pháp hoặc lồng ngoặc quá sâu
    check_expr(NULL, 77.0, 77.0, "null_safe");
    check_expr("", 88.0, 88.0, "empty_safe");
    check_expr("???invalid???", 99.0, 99.0, "invalid_syntax_fallback");

    char deep[512];
    memset(deep, '(', 200);
    deep[200] = '1';
    memset(deep + 201, ')', 200);
    deep[401] = '\0';
    check_expr(deep, 55.0, 55.0, "deep_recursion_guard");

    if (gFailures > 0) {
        fprintf(stderr, "\nFAILED %d test(s)!\n", gFailures);
        return 1;
    }
    printf("\nAll MAML expression engine tests PASSED!\n");
    return 0;
}
