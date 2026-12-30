import 'package:flutter/material.dart';
import '../../widgets/service_page.dart';

const kBeautyColor = Color(0xFF9B2193);

const hairServices = [
  {
    'icon': '💇🏾‍♀️',
    'name': 'Braiding',
    'desc': 'Braids and cornrows in the style and length you choose.',
    'duration': '2–6 hrs',
  },
  {
    'icon': '🎀',
    'name': 'Weaving',
    'desc': 'Weaves and extensions, sewn in and styled at home.',
    'duration': '2–4 hrs',
  },
  {
    'icon': '👩🏾',
    'name': 'Wig Styling & Fitting',
    'desc': 'Wigs fitted, cut and styled to suit you.',
    'duration': '1–3 hrs',
  },
  {
    'icon': '🌿',
    'name': 'Natural Hair Styling',
    'desc': 'Washing, treating and styling natural hair.',
    'duration': '1–3 hrs',
  },
];

const barberServices = [
  {
    'icon': '💈',
    'name': 'Haircut',
    'desc': 'A fresh cut at home, from simple trims to fades.',
    'duration': '30–60 mins',
  },
  {
    'icon': '🧔🏾',
    'name': 'Beard Trimming',
    'desc': 'Your beard trimmed, shaped and lined up.',
    'duration': '20–40 mins',
  },
  {
    'icon': '🪒',
    'name': 'Shaving & Grooming',
    'desc': 'A clean, careful shave and tidy finish.',
    'duration': '20–40 mins',
  },
];

const makeupServices = [
  {
    'icon': '👰🏾',
    'name': 'Bridal Makeup',
    'desc': 'Wedding-day makeup for the bride, family and bridesmaids.',
    'duration': '1–3 hrs',
  },
  {
    'icon': '🎂',
    'name': 'Birthday Makeup',
    'desc': 'A special look for your birthday or photo shoot.',
    'duration': '1–2 hrs',
  },
  {
    'icon': '🎉',
    'name': 'Party & Event Makeup',
    'desc': 'Makeup for parties, dinners and special occasions.',
    'duration': '1–2 hrs',
  },
  {
    'icon': '💄',
    'name': 'Everyday Makeup',
    'desc': 'A light, natural look for work or a day out.',
    'duration': '30–60 mins',
  },
];

const nailServices = [
  {
    'icon': '💅🏾',
    'name': 'Manicure',
    'desc': 'Hands and nails cleaned, shaped and polished.',
    'duration': '45–60 mins',
  },
  {
    'icon': '🦶🏾',
    'name': 'Pedicure',
    'desc': 'Feet and toenails cleaned, shaped and polished.',
    'duration': '45–60 mins',
  },
  {
    'icon': '✨',
    'name': 'Nail Extensions',
    'desc': 'Longer nails in the shape, colour and design you like.',
    'duration': '1–2 hrs',
  },
];

const treatmentServices = [
  {
    'icon': '🧖🏾‍♀️',
    'name': 'Facial & Skincare',
    'desc': 'A relaxing facial, with products chosen for your skin.',
    'duration': '1 hr',
  },
  {
    'icon': '🌸',
    'name': 'Home Beauty Treatments',
    'desc': 'Selected treatments at home. Tell us what you would like.',
    'duration': 'Flexible',
  },
];

/// The beauty services, shared by every screen that lists services.
const beautyServices = [
  ...hairServices,
  ...barberServices,
  ...makeupServices,
  ...nailServices,
  ...treatmentServices,
];

IconData beautyServiceIcon(String name) => switch (name) {
      'Braiding' ||
      'Weaving' ||
      'Wig Styling & Fitting' ||
      'Natural Hair Styling' =>
        Icons.face_3_outlined,
      'Haircut' || 'Beard Trimming' || 'Shaving & Grooming' => Icons.content_cut,
      'Bridal Makeup' ||
      'Birthday Makeup' ||
      'Party & Event Makeup' ||
      'Everyday Makeup' =>
        Icons.brush_outlined,
      'Manicure' || 'Pedicure' || 'Nail Extensions' => Icons.back_hand_outlined,
      _ => Icons.spa_outlined,
    };

class BeautyHomeScreen extends StatelessWidget {
  const BeautyHomeScreen({super.key});

  @override
  Widget build(BuildContext context) => const ServicePage(
        category: 'Beauty Care',
        title: 'TEHCS Beauty Care',
        tagline: 'At your doorstep',
        about:
            'No need to travel to a salon or barbershop. Book a qualified beauty professional here, and they come to your home with what they need.',
        action: 'Choose a service',
        poster: 'assets/images/beauty.jpg',
        posterLabel:
            'TEHCS in-home beauty care: a barber, a makeup artist and a hairdresser at work',
        color: kBeautyColor,
        iconOf: beautyServiceIcon,
        sections: [
          ServiceSection(
              title: 'Hairdressing',
              text: 'Braids, weaves, wigs and natural hair.',
              photo: 'assets/images/services/natural_hair.jpg',
              services: hairServices),
          ServiceSection(title: 'Barbering', services: barberServices),
          ServiceSection(title: 'Makeup', services: makeupServices),
          ServiceSection(title: 'Nail care', services: nailServices),
          ServiceSection(
              title: 'Beauty treatments', services: treatmentServices),
        ],
        steps: [
          (
            Icons.checklist_rounded,
            'Choose your service',
            'Hair, barbering, makeup, nails or a facial.'
          ),
          (
            Icons.event_outlined,
            'Pick a date and time',
            'Pin your home on the map and tell us when suits you.'
          ),
          (
            Icons.handshake_outlined,
            'Agree the price',
            'We contact you to agree the price and confirm your booking.'
          ),
          (
            Icons.home_outlined,
            'We come to you',
            'A beauty professional comes to your home.'
          ),
        ],
        whyTitle: 'Why choose TEHCS Beauty Care?',
        reasons: [
          'Convenient service at home',
          'Professional and trusted beauticians',
          'Flexible booking times',
          'Safe and hygienic service',
          'For individuals, families and events',
          'Affordable, with the price agreed first',
        ],
        closing: 'Look good and feel good, without leaving home.',
      );
}
