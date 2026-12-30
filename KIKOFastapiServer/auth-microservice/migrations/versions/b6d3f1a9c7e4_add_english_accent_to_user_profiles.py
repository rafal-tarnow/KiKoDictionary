"""Add english_accent to user_profiles

Istniejący użytkownicy dostają 'en-US' (dotychczasowa wymowa).

Revision ID: b6d3f1a9c7e4
Revises: 24f4d8d8ec85
Create Date: 2026-12-30 15:00:00.000000

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = 'b6d3f1a9c7e4'
down_revision: Union[str, None] = '24f4d8d8ec85'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    """Upgrade schema."""
    with op.batch_alter_table('user_profiles', schema=None) as batch_op:
        batch_op.add_column(sa.Column('english_accent', sa.String(length=5), server_default='en-US', nullable=False))


def downgrade() -> None:
    """Downgrade schema."""
    with op.batch_alter_table('user_profiles', schema=None) as batch_op:
        batch_op.drop_column('english_accent')
