// pamtry SERVICE USER WORD: may this person sign in with this password? 0 means yes.
#include <security/pam_appl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
static const char *word;
static int talk(int n, const struct pam_message **m, struct pam_response **r, void *d) {
    *r = calloc(n, sizeof **r);
    for (int i = 0; i < n; i++) { printf("  [%d] %s\n", m[i]->msg_style, m[i]->msg); fflush(stdout); if (m[i]->msg_style <= 2) (*r)[i].resp = strdup(word); }
    return PAM_SUCCESS;
}
int main(int c, char **v) {
    struct pam_conv conv = {talk, 0}; pam_handle_t *h; word = strcmp(v[3], "FINGER") ? v[3] : "\001finger";
    int r = pam_start(v[1], v[2], &conv, &h); setbuf(stdout, 0);
    if (strcmp(word, "-")) { r = pam_authenticate(h, 0); printf("authenticate: %s\n", pam_strerror(h, r)); if (r) return 1; }
    r = pam_acct_mgmt(h, 0); printf("account: %s\n", pam_strerror(h, r));
    r = pam_setcred(h, PAM_ESTABLISH_CRED); printf("credentials: %s\n", pam_strerror(h, r));
    pam_end(h, r); return r;
}
