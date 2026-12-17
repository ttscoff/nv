#ifndef APEX_AST_MAN_H
#define APEX_AST_MAN_H

struct apex_cmark_node;

/* Forward declaration of options struct; full typedef lives in apex.h */
struct apex_options;

#ifdef __cplusplus
extern "C" {
#endif

char *apex_cmark_to_man_roff(struct apex_cmark_node *document, const struct apex_options *options);
char *apex_cmark_to_man_html(struct apex_cmark_node *document, const struct apex_options *options);

#ifdef __cplusplus
}
#endif

#endif
