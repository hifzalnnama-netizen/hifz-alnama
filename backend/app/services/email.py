"""Sends emails (codes and account updates) through SMTP, e.g. Brevo or Gmail.

If SMTP is not set up, nothing is sent and the caller keeps working (DEV_MODE shows codes in the app).
"""
import logging
import smtplib
import ssl
from email.message import EmailMessage
from email.utils import formataddr

from app import config

log = logging.getLogger("email")


def enabled():
    return bool(config.SMTP_HOST and config.SMTP_USER and config.SMTP_PASS)


def send(to, subject, body):
    """Returns True if the email was sent. Never raises, so a mail problem can't break a request."""
    if not enabled() or not to:
        return False
    msg = EmailMessage()
    msg["From"] = formataddr(("حفظ النعمة", config.SMTP_FROM))
    msg["To"] = to
    msg["Subject"] = subject
    msg.set_content(body)
    try:
        if config.SMTP_PORT == 465:  # port 465 is SSL from the start; other ports (587) upgrade with STARTTLS
            with smtplib.SMTP_SSL(config.SMTP_HOST, 465, context=ssl.create_default_context(), timeout=15) as smtp:
                smtp.login(config.SMTP_USER, config.SMTP_PASS)
                smtp.send_message(msg)
        else:
            with smtplib.SMTP(config.SMTP_HOST, config.SMTP_PORT, timeout=15) as smtp:
                smtp.starttls(context=ssl.create_default_context())
                smtp.login(config.SMTP_USER, config.SMTP_PASS)
                smtp.send_message(msg)
        return True
    except (smtplib.SMTPException, OSError) as e:
        log.warning("Email to %s failed: %s", to, e)
        return False


def send_code(to, code, purpose):
    if purpose == "RESET":
        subject = "رمز استعادة كلمة المرور - حفظ النعمة"
        intro = "استخدم هذا الرمز لتغيير كلمة المرور في تطبيق حفظ النعمة:"
    elif purpose == "VERIFY":
        subject = "تأكيد البريد الإلكتروني - حفظ النعمة"
        intro = "استخدم هذا الرمز لتأكيد بريد منشأتك في تطبيق حفظ النعمة:"
    else:
        subject = "رمز الدخول - حفظ النعمة"
        intro = "استخدم هذا الرمز لتسجيل الدخول في تطبيق حفظ النعمة:"
    body = f"{intro}\n\n{code}\n\nالرمز صالح لمدة 5 دقائق. إذا لم تطلبه فتجاهل هذه الرسالة."
    return send(to, subject, body)
