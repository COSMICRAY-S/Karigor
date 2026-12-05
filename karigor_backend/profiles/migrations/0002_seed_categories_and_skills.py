"""Data migration seeding canonical bilingual ServiceCategory and Skill records."""

from django.db import migrations


DEFAULT_CATEGORIES = [
    ('gas', 'Gas Line', 'গ্যাস লাইন', '🔥', 1, [
        ('gas-leak-repair', 'Gas Leak Repair', 'গ্যাস লিক মেরামত'),
        ('stove-installation', 'Stove & Burner Setup', 'চুলা ও বার্নার সেটআপ'),
    ]),
    ('electrician', 'Electrician', 'ইলেকট্রিশিয়ান', '🔌', 2, [
        ('house-wiring', 'House Wiring', 'বাসার ওয়্যারিং'),
        ('switchboard-repair', 'Switchboard & Breaker Repair', 'সুইচবোর্ড ও ব্রেকার মেরামত'),
    ]),
    ('plumber', 'Plumber', 'প্লাম্বার', '🚰', 3, [
        ('pipe-leak-fix', 'Pipe Leak Repair', 'পাইপ লিক মেরামত'),
        ('bathroom-fittings', 'Bathroom Fittings', 'বাথরুম ফিটিংস'),
    ]),
    ('carpenter', 'Carpenter', 'কাঠমিস্ত্রি', '🪚', 4, [
        ('door-window-repair', 'Door & Window Repair', 'দরজা ও জানালা মেরামত'),
        ('furniture-making', 'Furniture Repair & Polish', 'ফার্নিচার মেরামত ও পলিশ'),
    ]),
    ('ac-fridge', 'AC & Fridge Repair', 'এসি ও ফ্রিজ', '❄️', 5, [
        ('ac-servicing', 'AC Servicing & Gas Refill', 'এসি সার্ভিসিং ও গ্যাস রিফিল'),
        ('fridge-cooling', 'Refrigerator Cooling Repair', 'ফ্রিজ কুলিং মেরামত'),
    ]),
    ('painter', 'Painter', 'রং মিস্ত্রি', '🎨', 6, [
        ('interior-painting', 'Interior Wall Painting', 'ভেতরের দেয়াল রং'),
        ('weather-coat', 'Exterior Weather Coat', 'বাইরের ওয়েদার কোট'),
    ]),
    ('tailor', 'Tailor', 'দর্জি', '🪡', 7, [
        ('alterations', 'Dress Alterations', 'পোশাক অল্টারেশন'),
    ]),
    ('mechanic', 'Auto Mechanic', 'গাড়ি মেকানিক', '🔧', 8, [
        ('engine-tuneup', 'Engine & Battery Check', 'ইঞ্জিন ও ব্যাটারি চেক'),
    ]),
    ('appliances', 'Home Appliances', 'গৃহস্থালি যন্ত্রপাতি', '🧰', 9, [
        ('washing-machine', 'Washing Machine & Microwave', 'ওয়াশিং মেশিন ও মাইক্রোওয়েভ'),
    ]),
    ('mason', 'Mason', 'রাজমিস্ত্রি', '🧱', 10, [
        ('tiles-plaster', 'Tiles & Plaster Work', 'টাইলস ও প্লাস্টার কাজ'),
    ]),
    ('welder', 'Welder', 'ওয়েল্ডার', '⚡', 11, [
        ('grill-gate', 'Grill & Gate Welding', 'গ্রিল ও গেট ওয়েল্ডিং'),
    ]),
    ('cleaning', 'Cleaning', 'ক্লিনিং', '🧹', 12, [
        ('deep-cleaning', 'Home Deep Cleaning', 'বাসা ডিপ ক্লিনিং'),
    ]),
]


def seed_categories_and_skills(apps, schema_editor):
    ServiceCategory = apps.get_model('profiles', 'ServiceCategory')
    Skill = apps.get_model('profiles', 'Skill')

    for slug, name_en, name_bn, icon, sort_order, skills in DEFAULT_CATEGORIES:
        cat, _ = ServiceCategory.objects.update_or_create(
            slug=slug,
            defaults={
                'name_en': name_en,
                'name_bn': name_bn,
                'icon': icon,
                'sort_order': sort_order,
                'is_active': True,
            },
        )
        for skill_slug, s_en, s_bn in skills:
            Skill.objects.update_or_create(
                slug=skill_slug,
                defaults={
                    'category': cat,
                    'name_en': s_en,
                    'name_bn': s_bn,
                    'is_active': True,
                },
            )


def unseed_categories_and_skills(apps, schema_editor):
    ServiceCategory = apps.get_model('profiles', 'ServiceCategory')
    slugs = [item[0] for item in DEFAULT_CATEGORIES]
    ServiceCategory.objects.filter(slug__in=slugs).delete()


class Migration(migrations.Migration):

    dependencies = [
        ('profiles', '0001_initial'),
    ]

    operations = [
        migrations.RunPython(seed_categories_and_skills, unseed_categories_and_skills),
    ]
