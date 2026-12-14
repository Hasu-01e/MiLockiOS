#include "MAMLExprEval.h"
#include <ctype.h>
#include <math.h>
#include <stdlib.h>
#include <string.h>

#define MAML_MAX_DEPTH 64
#define MAML_EPSILON   1e-9

typedef struct {
    const char *src;
    size_t pos;
    int depth;
    int hadError;
} ExprCursor;

static void skip_spaces(ExprCursor *c) {
    while (c->src[c->pos] && isspace((unsigned char)c->src[c->pos])) {
        c->pos++;
    }
}

static double parse_ternary(ExprCursor *c);

static void parse_arg_list(ExprCursor *c, double *args, int maxArgs, int *outCount) {
    *outCount = 0;
    skip_spaces(c);
    if (c->src[c->pos] == '(') c->pos++;
    skip_spaces(c);
    if (c->src[c->pos] == ')') {
        c->pos++;
        return;
    }
    while (c->src[c->pos] && *outCount < maxArgs) {
        args[*outCount] = parse_ternary(c);
        (*outCount)++;
        skip_spaces(c);
        if (c->src[c->pos] == ',') {
            c->pos++;
        } else {
            break;
        }
    }
    skip_spaces(c);
    if (c->src[c->pos] == ')') c->pos++;
}

static double parse_primary(ExprCursor *c) {
    if (++c->depth > MAML_MAX_DEPTH) {
        c->hadError = 1;
        c->depth--;
        return 0.0;
    }

    skip_spaces(c);
    char ch = c->src[c->pos];
    double result = 0.0;

    if (ch == '+') {
        c->pos++;
        result = parse_primary(c);
    } else if (ch == '-') {
        c->pos++;
        result = -parse_primary(c);
    } else if (ch == '!') {
        c->pos++;
        result = (fabs(parse_primary(c)) < MAML_EPSILON) ? 1.0 : 0.0;
    } else if (ch == '(') {
        c->pos++;
        result = parse_ternary(c);
        skip_spaces(c);
        if (c->src[c->pos] == ')') c->pos++;
    } else if (isdigit((unsigned char)ch) || ch == '.') {
        char *endPtr = NULL;
        result = strtod(c->src + c->pos, &endPtr);
        if (endPtr && endPtr > c->src + c->pos) {
            c->pos = (size_t)(endPtr - c->src);
        } else {
            c->hadError = 1;
        }
    } else if (ch == '#') {
        // Biến MAML chưa định nghĩa (VD: #unlocker.move_x, #weather_temp) mặc định bằng 0.0 đúng chuẩn MIUI/HyperOS
        c->pos++;
        while (isalnum((unsigned char)c->src[c->pos]) || c->src[c->pos] == '_' || c->src[c->pos] == '.') {
            c->pos++;
        }
        result = 0.0;
    } else if (isalpha((unsigned char)ch) || ch == '_') {
        size_t start = c->pos;
        while (isalnum((unsigned char)c->src[c->pos]) || c->src[c->pos] == '_') {
            c->pos++;
        }
        size_t len = c->pos - start;
        char fn[32] = {0};
        if (len < sizeof(fn)) {
            memcpy(fn, c->src + start, len);
        }

        skip_spaces(c);
        if (c->src[c->pos] == '(') {
            double args[8] = {0};
            int count = 0;
            parse_arg_list(c, args, 8, &count);

            if (strcmp(fn, "int") == 0 || strcmp(fn, "floor") == 0) {
                result = (count >= 1) ? floor(args[0]) : 0.0;
            } else if (strcmp(fn, "ceil") == 0) {
                result = (count >= 1) ? ceil(args[0]) : 0.0;
            } else if (strcmp(fn, "round") == 0) {
                result = (count >= 1) ? round(args[0]) : 0.0;
            } else if (strcmp(fn, "abs") == 0) {
                result = (count >= 1) ? fabs(args[0]) : 0.0;
            } else if (strcmp(fn, "sin") == 0) {
                result = (count >= 1) ? sin(args[0]) : 0.0;
            } else if (strcmp(fn, "cos") == 0) {
                result = (count >= 1) ? cos(args[0]) : 0.0;
            } else if (strcmp(fn, "tan") == 0) {
                result = (count >= 1) ? tan(args[0]) : 0.0;
            } else if (strcmp(fn, "sqrt") == 0) {
                result = (count >= 1 && args[0] >= 0.0) ? sqrt(args[0]) : 0.0;
            } else if (strcmp(fn, "pow") == 0 && count >= 2) {
                result = pow(args[0], args[1]);
            } else if (strcmp(fn, "min") == 0 && count >= 2) {
                result = fmin(args[0], args[1]);
            } else if (strcmp(fn, "max") == 0 && count >= 2) {
                result = fmax(args[0], args[1]);
            } else if (strcmp(fn, "clamp") == 0 && count >= 3) {
                result = fmin(fmax(args[0], args[1]), args[2]);
            } else if (strcmp(fn, "eq") == 0 && count >= 2) {
                result = (fabs(args[0] - args[1]) < 1e-6) ? 1.0 : 0.0;
            } else if (strcmp(fn, "ne") == 0 && count >= 2) {
                result = (fabs(args[0] - args[1]) >= 1e-6) ? 1.0 : 0.0;
            } else if (strcmp(fn, "gt") == 0 && count >= 2) {
                result = (args[0] > args[1]) ? 1.0 : 0.0;
            } else if (strcmp(fn, "ge") == 0 && count >= 2) {
                result = (args[0] >= args[1]) ? 1.0 : 0.0;
            } else if (strcmp(fn, "lt") == 0 && count >= 2) {
                result = (args[0] < args[1]) ? 1.0 : 0.0;
            } else if (strcmp(fn, "le") == 0 && count >= 2) {
                result = (args[0] <= args[1]) ? 1.0 : 0.0;
            } else if (strcmp(fn, "not") == 0 && count >= 1) {
                result = (fabs(args[0]) < MAML_EPSILON) ? 1.0 : 0.0;
            } else if (strcmp(fn, "and") == 0 && count >= 2) {
                result = (fabs(args[0]) > MAML_EPSILON && fabs(args[1]) > MAML_EPSILON) ? 1.0 : 0.0;
            } else if (strcmp(fn, "or") == 0 && count >= 2) {
                result = (fabs(args[0]) > MAML_EPSILON || fabs(args[1]) > MAML_EPSILON) ? 1.0 : 0.0;
            } else if (strcmp(fn, "ifelse") == 0 && count >= 3) {
                // Hỗ trợ cả ifelse(c1, v1, v2) lẫn ifelse(c1, v1, c2, v2, default) của MAML
                int matched = 0;
                for (int i = 0; i + 1 < count; i += 2) {
                    if (fabs(args[i]) > MAML_EPSILON) {
                        result = args[i + 1];
                        matched = 1;
                        break;
                    }
                }
                if (!matched && (count % 2 == 1)) {
                    result = args[count - 1];
                }
            } else if (strcmp(fn, "digit") == 0 && count >= 2) {
                // digit(num, pos): lấy chữ số ở vị trí pos (1 = hàng đơn vị, 2 = hàng chục...)
                long long n = llabs((long long)floor(args[0]));
                int p = (int)floor(args[1]);
                for (int k = 1; k < p && n > 0; k++) n /= 10;
                result = (p >= 1) ? (double)(n % 10) : 0.0;
            } else if (strcmp(fn, "isnull") == 0 && count >= 1) {
                result = (fabs(args[0]) < MAML_EPSILON) ? 1.0 : 0.0;
            }
        } else if (strcmp(fn, "true") == 0) {
            result = 1.0;
        } else if (strcmp(fn, "false") == 0) {
            result = 0.0;
        }
    } else {
        c->hadError = 1;
    }

    c->depth--;
    return result;
}

static double parse_mul(ExprCursor *c) {
    double left = parse_primary(c);
    while (!c->hadError) {
        skip_spaces(c);
        char op = c->src[c->pos];
        if (op == '*' || op == '/' || op == '%') {
            c->pos++;
            double right = parse_primary(c);
            if (op == '*') left *= right;
            else if (op == '/') left = (fabs(right) > MAML_EPSILON) ? (left / right) : 0.0;
            else left = (fabs(right) > MAML_EPSILON) ? fmod(left, right) : 0.0;
        } else {
            break;
        }
    }
    return left;
}

static double parse_add(ExprCursor *c) {
    double left = parse_mul(c);
    while (!c->hadError) {
        skip_spaces(c);
        char op = c->src[c->pos];
        if (op == '+' || op == '-') {
            c->pos++;
            double right = parse_mul(c);
            if (op == '+') left += right;
            else left -= right;
        } else {
            break;
        }
    }
    return left;
}

static double parse_rel(ExprCursor *c) {
    double left = parse_add(c);
    while (!c->hadError) {
        skip_spaces(c);
        if (c->src[c->pos] == '<' && c->src[c->pos + 1] == '=') {
            c->pos += 2;
            left = (left <= parse_add(c)) ? 1.0 : 0.0;
        } else if (c->src[c->pos] == '>' && c->src[c->pos + 1] == '=') {
            c->pos += 2;
            left = (left >= parse_add(c)) ? 1.0 : 0.0;
        } else if (c->src[c->pos] == '<') {
            c->pos++;
            left = (left < parse_add(c)) ? 1.0 : 0.0;
        } else if (c->src[c->pos] == '>') {
            c->pos++;
            left = (left > parse_add(c)) ? 1.0 : 0.0;
        } else {
            break;
        }
    }
    return left;
}

static double parse_eq(ExprCursor *c) {
    double left = parse_rel(c);
    while (!c->hadError) {
        skip_spaces(c);
        if (c->src[c->pos] == '=' && c->src[c->pos + 1] == '=') {
            c->pos += 2;
            left = (fabs(left - parse_rel(c)) < 1e-6) ? 1.0 : 0.0;
        } else if (c->src[c->pos] == '!' && c->src[c->pos + 1] == '=') {
            c->pos += 2;
            left = (fabs(left - parse_rel(c)) >= 1e-6) ? 1.0 : 0.0;
        } else {
            break;
        }
    }
    return left;
}

static double parse_and(ExprCursor *c) {
    double left = parse_eq(c);
    while (!c->hadError) {
        skip_spaces(c);
        if (c->src[c->pos] == '&' && c->src[c->pos + 1] == '&') {
            c->pos += 2;
            double right = parse_eq(c);
            left = (fabs(left) > MAML_EPSILON && fabs(right) > MAML_EPSILON) ? 1.0 : 0.0;
        } else {
            break;
        }
    }
    return left;
}

static double parse_or(ExprCursor *c) {
    double left = parse_and(c);
    while (!c->hadError) {
        skip_spaces(c);
        if (c->src[c->pos] == '|' && c->src[c->pos + 1] == '|') {
            c->pos += 2;
            double right = parse_and(c);
            left = (fabs(left) > MAML_EPSILON || fabs(right) > MAML_EPSILON) ? 1.0 : 0.0;
        } else {
            break;
        }
    }
    return left;
}

static double parse_ternary(ExprCursor *c) {
    double cond = parse_or(c);
    skip_spaces(c);
    if (!c->hadError && c->src[c->pos] == '?') {
        c->pos++;
        double trueVal = parse_ternary(c);
        skip_spaces(c);
        double falseVal = 0.0;
        if (c->src[c->pos] == ':') {
            c->pos++;
            falseVal = parse_ternary(c);
        }
        return (fabs(cond) > MAML_EPSILON) ? trueVal : falseVal;
    }
    return cond;
}

double maml_eval_expr(const char *expr, double defaultValue) {
    if (!expr) return defaultValue;
    ExprCursor cursor = { .src = expr, .pos = 0, .depth = 0, .hadError = 0 };
    skip_spaces(&cursor);
    if (!cursor.src[cursor.pos]) return defaultValue;

    double val = parse_ternary(&cursor);
    if (cursor.hadError || isnan(val) || isinf(val)) {
        return defaultValue;
    }
    return val;
}
