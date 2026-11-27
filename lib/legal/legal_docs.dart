/// The privacy policy and terms, shown in the app (see LegalScreen).
///
/// Copied from the landing site, live at
/// https://ridethrottlelanding.vercel.app/privacy and /terms (the files are
/// `../throttle_landing/privacy.html` and `terms.html`); keep the two in
/// step. In the text, **bold** and [links](url).
library;

import '../screens/legal_screen.dart';

const privacyPolicy = LegalDoc(
  title: 'Privacy Policy',
  updated: 'Last updated 19 November 2026',
  blocks: [
    LegalBlock.paragraph(
        'This policy explains what personal information Throttle collects on this website, why, and what you can do about it. Contact us at [blackstellarholdings@gmail.com](mailto:blackstellarholdings@gmail.com) with any privacy question or request.'),
    LegalBlock.heading('1. What we collect'),
    LegalBlock.bullet(
        '**When you pre-register:** your email address, the username you choose and, if you give it, your bike.'),
    LegalBlock.bullet(
        '**Payment details:** handled by Paddle, our reseller. Your card details go straight to Paddle; we never see or store them. Paddle tells us the payment status, amount, currency and its customer and transaction IDs.'),
    LegalBlock.bullet(
        '**Where you came from:** campaign tags in the link you followed (such as utm_source) and the referring website, so we know which posts bring riders in.'),
    LegalBlock.bullet(
        '**How the site is used:** page views and form steps (for example, opening checkout), linked to a random visitor ID stored in your browser. We also use Google Analytics, which collects usage data such as pages visited, device and approximate location.'),
    LegalBlock.heading('2. Why we use it'),
    LegalBlock.bullet(
        'To process your pre-registration, reserve your username and attach Throttle Pro to your app account (to perform our agreement with you).'),
    LegalBlock.bullet(
        'To email you when Throttle launches and about your pre-registration.'),
    LegalBlock.bullet(
        'To understand and improve the website and our marketing (our legitimate interest).'),
    LegalBlock.bullet('To prevent fraud and meet legal and tax obligations.'),
    LegalBlock.paragraph(
        'We don\'t sell your personal information, and we don\'t send marketing emails beyond launch news without your consent.'),
    LegalBlock.heading('3. Who we share it with'),
    LegalBlock.bullet(
        '**Paddle**, which processes payments as Merchant of Record under its own [privacy policy](https://www.paddle.com/legal/privacy).'),
    LegalBlock.bullet('**Supabase**, which hosts our database.'),
    LegalBlock.bullet('**Vercel**, which hosts the website.'),
    LegalBlock.bullet('**Google**, for Google Analytics.'),
    LegalBlock.paragraph(
        'These providers may store data outside your country. We only share what each one needs to provide its service. We may also disclose information if the law requires it.'),
    LegalBlock.heading('4. Cookies and browser storage'),
    LegalBlock.paragraph(
        'Google Analytics sets cookies to count visits. The site also stores a few small values in your browser: your light or dark theme choice, a random visitor ID, and the campaign that brought you here. You can clear these at any time in your browser settings, or block analytics cookies with your browser or an extension.'),
    LegalBlock.heading('5. How long we keep it'),
    LegalBlock.paragraph(
        'We keep pre-registration records for as long as needed to provide Throttle Pro and to meet tax and accounting rules. Usage data is kept for up to 26 months. If you ask us to delete your data, we\'ll do so unless we have to keep it by law.'),
    LegalBlock.heading('6. Your rights'),
    LegalBlock.paragraph(
        'You can ask us to access, correct, delete or export your personal information, or object to how we use it. Email [blackstellarholdings@gmail.com](mailto:blackstellarholdings@gmail.com) and we\'ll reply within 30 days. Depending on where you live, you may also be able to complain to your local data protection authority.'),
    LegalBlock.heading('7. Children'),
    LegalBlock.paragraph(
        'Throttle is not meant for children under 16, and we don\'t knowingly collect their information.'),
    LegalBlock.heading('8. Changes'),
    LegalBlock.paragraph(
        'We may update this policy. The date at the top shows the latest version.'),
  ],
);

const termsOfUse = LegalDoc(
  title: 'Terms of Service',
  updated: 'Last updated 19 November 2026',
  blocks: [
    LegalBlock.paragraph(
        'These terms cover the Throttle website and the Throttle Pro pre-registration. By pre-registering you agree to them. If you don\'t agree, please don\'t pre-register.'),
    LegalBlock.heading('1. Who we are'),
    LegalBlock.paragraph(
        'Throttle ("we", "us") makes Throttle, a ride tracker and social app for motorcyclists. Contact us at [blackstellarholdings@gmail.com](mailto:blackstellarholdings@gmail.com).'),
    LegalBlock.heading('2. Our reseller, Paddle'),
    LegalBlock.paragraph(
        'Our order process is run by our online reseller [Paddle.com](https://www.paddle.com). Paddle is the Merchant of Record for all our orders: it takes your payment, charges any sales tax or VAT, and issues your receipt. Paddle\'s [buyer terms](https://www.paddle.com/legal/checkout-buyer-terms) apply to your purchase. Paddle handles payment questions and refunds, and we\'re happy to help too.'),
    LegalBlock.heading('3. What pre-registration is'),
    LegalBlock.bullet('Pre-registration costs **US\$9.99**.'),
    LegalBlock.bullet(
        'It gives you **Throttle Pro** on your account when the app launches on iOS and Android, at no further cost for the Pro period offered to founding riders at launch.'),
    LegalBlock.bullet(
        'If you choose a username when you pre-register, it is reserved for you once your payment is confirmed. If someone else\'s payment for the same name lands first, your payment still counts and you pick another name in the app.'),
    LegalBlock.bullet(
        'To claim Pro and your username, sign in to the app with the same email you used to pre-register.'),
    LegalBlock.bullet(
        'After launch, Throttle Pro is planned to cost US\$49.99 a year. Prices after launch may change, and the app\'s own terms will apply to it.'),
    LegalBlock.heading('4. Launch timing'),
    LegalBlock.paragraph(
        'We\'re in final testing and aim to launch as soon as we can, but we can\'t promise a launch date. We\'ll email you when Throttle is ready. If we decide not to launch Throttle Pro, we\'ll refund every pre-registration in full.'),
    LegalBlock.heading('5. Refunds'),
    LegalBlock.paragraph(
        'You can get a full refund within 14 days of paying. See our refund policy for how.'),
    LegalBlock.heading('6. Your account and username'),
    LegalBlock.paragraph(
        'Usernames must be 3 to 24 lowercase letters, numbers or underscores. We may refuse or remove a username that impersonates someone, is offensive, or infringes someone\'s rights, and if so we\'ll let you pick another one or refund you.'),
    LegalBlock.heading('7. Acceptable use'),
    LegalBlock.paragraph(
        'Don\'t misuse the website: no attempts to break or overload it, scrape it, get around its security, or pre-register using someone else\'s details or payment method.'),
    LegalBlock.heading('8. Our content'),
    LegalBlock.paragraph(
        'The website, the Throttle name and logo, and the app are owned by us. You may share links to the site, but please don\'t copy or reuse our content or branding without permission.'),
    LegalBlock.heading('9. Liability'),
    LegalBlock.paragraph(
        'The website is provided "as is". To the extent the law allows, we aren\'t liable for indirect or consequential losses, and our total liability to you for the pre-registration is limited to the amount you paid. Nothing in these terms limits rights you have under consumer law that can\'t be excluded.'),
    LegalBlock.heading('10. Changes to these terms'),
    LegalBlock.paragraph(
        'We may update these terms. The date at the top shows the latest version. Changes won\'t take away anything you already paid for.'),
    LegalBlock.heading('11. Governing law'),
    LegalBlock.paragraph(
        'These terms are governed by the laws of Nepal. If you live elsewhere, you keep any consumer protections the law of your country gives you.'),
    LegalBlock.heading('12. Contact'),
    LegalBlock.paragraph(
        'Questions about these terms? Email [blackstellarholdings@gmail.com](mailto:blackstellarholdings@gmail.com).'),
  ],
);
