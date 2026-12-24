import { useState } from 'react';
import {
  Box,
  Button,
  Divider,
  Dropdown,
  Icon,
  Input,
  NoticeBox,
  Section,
  Stack,
  Table,
  Tabs,
} from 'tgui-core/components';
import { createSearch } from 'tgui-core/string';
import { useBackend } from '../backend';
import { Window } from '../layouts';

type BrigTimerData = {
  occupant: string;
  timing: boolean;
  prisoner_hasrec: boolean;
  prisoner_name: string;
  cell_id: string;
  crimes: string;
  brigged_by: string;
  time_set: string;
  time_left: string;
  isAllowed: boolean;
  prisoner_time: number;
  prisoner_time_min: number;
  prisoner_time_max: number;
  prisoner_time_display: string;
  prisoner_recidivism_count: number;
  selected_charges: string[];
  selected_modifiers: string[];
  spns: string[];
  charges: string[];
  modifiers: string[];
};

const chargeGroups = [
  { id: '1', label: '1XX', tooltip: 'Малые правонарушения' },
  { id: '2', label: '2XX', tooltip: 'Правонарушения средней тяжести' },
  { id: '3', label: '3XX', tooltip: 'Тяжкие правонарушения' },
  { id: '4', label: '4XX', tooltip: 'Особо тяжкие правонарушения' },
  { id: '5', label: '5XX', tooltip: 'Особые меры' },
];

const modifierTooltips: Record<string, string> = {
  'Явка с повинной':
    'Смягчает срок на 50%. Вместе с сотрудничеством со службой безопасности — на 75%. Смягчающие и отягчающие обстоятельства взаимно компенсируются.',
  'Сотрудничество со службой безопасности':
    'Смягчает срок на 50%. Вместе с явкой с повинной — на 75%. Смягчающие и отягчающие обстоятельства взаимно компенсируются.',
  'Отсутствие умысла':
    'Понижает категорию тяжести каждого выбранного правонарушения на одну ступень перед расчётом срока.',
  'Пособничество':
    'В текущей реализации не изменяет расчёт срока автоматически.',
  'Отказ от сотрудничества':
    'Увеличивает срок на 50%. Вместе с должностным преступлением — вдвое. Смягчающие и отягчающие обстоятельства взаимно компенсируются.',
  'Рецидив':
    'Добавляет 5 минут за каждое предыдущее нарушение, указанное в счётчике рецидива.',
  'Должностное преступление':
    'Увеличивает срок на 50%. Вместе с отказом от сотрудничества — вдвое. Смягчающие и отягчающие обстоятельства взаимно компенсируются.',
};

export const BrigTimer = (_props: unknown) => {
  const { act, data } = useBackend<BrigTimerData>();
  const [chargeSearch, setChargeSearch] = useState('');
  const [prisonerSearch, setPrisonerSearch] = useState('');
  const [chargeGroup, setChargeGroup] = useState('1');

  const hasSentenceRange =
    data.prisoner_time_min !== null &&
    data.prisoner_time_max !== null &&
    data.prisoner_time_min >= 0 &&
    data.prisoner_time_max >= 0;

  const canStart =
    !!data.prisoner_name &&
    data.selected_charges.length > 0 &&
    !!data.prisoner_time &&
    data.prisoner_time >= 1 &&
    data.prisoner_time <= 60 &&
    data.isAllowed;

  const visibleCharges = data.charges
    .filter(createSearch(chargeSearch, (charge) => charge))
    .filter((charge) => charge[0] === chargeGroup);

  const visiblePrisoners = data.spns.filter(
    createSearch(prisonerSearch, (name) => name),
  );

  const toggleCharge = (charge: string) => {
    if (data.selected_charges.includes(charge)) {
      act('remove_charge', { charge });
    } else {
      act('add_charge', { charge });
    }
  };

  const toggleModifier = (modifier: string) => {
    if (data.selected_modifiers.includes(modifier)) {
      act('remove_modifier', { modifier });
    } else {
      act('add_modifier', { modifier });
    }
  };

  return (
    <Window
      title={`Бриг · ${data.cell_id}`}
      theme="security"
      width={820}
      height={720}
    >
      <Window.Content scrollable>
        {data.timing ? (
          <ActiveSentence />
        ) : (
          <>
            <Section
              title="Заключённый"
              buttons={
                <Box color="label">
                  <Icon name="users" mr={0.5} />
                  Рядом: {data.spns.length}
                </Box>
              }
            >
              <Stack align="center">
                <Stack.Item grow>
                  <Input
                    fluid
                    placeholder="Поиск заключённого…"
                    value={prisonerSearch}
                    onChange={setPrisonerSearch}
                  />
                  <Box mt={0.5}>
                    <Dropdown
                      width="100%"
                      options={visiblePrisoners}
                      selected={data.prisoner_name}
                      disabled={!data.isAllowed || !data.spns.length}
                      onSelected={(value) =>
                        act('prisoner_name', { prisoner_name: value })
                      }
                    />
                  </Box>
                </Stack.Item>
              </Stack>
            </Section>

            <Stack fill>
              <Stack.Item width="58%">
                <Section
                  fill
                  scrollable
                  title="Статьи Space Law"
                  buttons={
                    <Box color="label">
                      {data.selected_charges.length} выбрано
                    </Box>
                  }
                >
                  <Input
                    fluid
                    placeholder="Поиск по номеру или названию…"
                    value={chargeSearch}
                    onChange={setChargeSearch}
                  />
                  <Tabs mt={1}>
                    {chargeGroups.map((group) => (
                      <Tabs.Tab
                        key={group.id}
                        selected={chargeGroup === group.id}
                        onClick={() => setChargeGroup(group.id)}
                        tooltip={group.tooltip}
                      >
                        {group.label}
                      </Tabs.Tab>
                    ))}
                  </Tabs>
                  <Table mt={1}>
                    {visibleCharges.map((charge) => {
                      const selected = data.selected_charges.includes(charge);
                      return (
                        <Table.Row key={charge}>
                          <Table.Cell>
                            <Box color={selected ? 'white' : 'label'} bold={selected}>
                              {charge}
                            </Box>
                          </Table.Cell>
                          <Table.Cell style={{ textAlign: 'right', width: '112px' }}>
                            <Button
                              icon={selected ? 'check' : 'plus'}
                              selected={selected}
                              color={selected ? 'bad' : undefined}
                              disabled={!data.isAllowed}
                              onClick={() => toggleCharge(charge)}
                            >
                              {selected ? 'Выбрана' : 'Добавить'}
                            </Button>
                          </Table.Cell>
                        </Table.Row>
                      );
                    })}
                  </Table>
                  {!visibleCharges.length && (
                    <Box color="label" textAlign="center" mt={2}>
                      Статьи не найдены.
                    </Box>
                  )}
                </Section>
              </Stack.Item>

              <Stack.Item width="42%">
                <Section
                  fill
                  scrollable
                  title="Обстоятельства"
                  buttons={
                    <Box color="label">
                      {data.selected_modifiers.length} выбрано
                    </Box>
                  }
                >
                  <Box color="label" mb={1}>
                    Отметьте применимые обстоятельства.
                  </Box>
                  <Stack vertical>
                    {data.modifiers.map((modifier) => {
                      const selected =
                        data.selected_modifiers.includes(modifier);
                      return (
                        <Stack.Item key={modifier}>
                          <Stack align="center">
                            <Stack.Item grow>
                              <Button
                                fluid
                                selected={selected}
                                color={selected ? 'bad' : 'default'}
                                icon={selected ? 'check-square' : 'square'}
                                disabled={!data.isAllowed}
                                tooltip={modifierTooltips[modifier]}
                                onClick={() => toggleModifier(modifier)}
                              >
                                {modifier}
                              </Button>
                            </Stack.Item>
                            {modifier === 'Рецидив' && selected && (
                              <Stack.Item>
                                <Button
                                  icon="edit"
                                  disabled={!data.isAllowed}
                                  onClick={() => act('recidivism_count')}
                                >
                                  {data.prisoner_recidivism_count}
                                </Button>
                              </Stack.Item>
                            )}
                          </Stack>
                        </Stack.Item>
                      );
                    })}
                  </Stack>
                </Section>
              </Stack.Item>
            </Stack>

            {data.selected_charges.length > 0 && (
              <Section title="Выбранные статьи">
                <Stack wrap="wrap">
                  {data.selected_charges.map((charge) => (
                    <Stack.Item key={charge}>
                      <Button
                        icon="times"
                        color="bad"
                        disabled={!data.isAllowed}
                        onClick={() => toggleCharge(charge)}
                      >
                        {charge}
                      </Button>
                    </Stack.Item>
                  ))}
                </Stack>
              </Section>
            )}

            <Section title="Срок заключения">
              {hasSentenceRange ? (
                <>
                  <Stack align="center">
                    <Stack.Item grow>
                      <Box color="label">Допустимый диапазон: {data.prisoner_time_min}–{data.prisoner_time_max} мин.</Box>
                      <Box fontSize="1.8rem" bold color="white">
                        {data.prisoner_time ?? '—'}
                        <Box inline fontSize="1rem" color="label" ml={0.5}>
                          мин.
                        </Box>
                      </Box>
                    </Stack.Item>
                  </Stack>
                  <Divider />
                  <Stack align="center">
                    <Stack.Item grow>
                      <Button
                        fluid
                        icon="minus"
                        disabled={!data.isAllowed || data.prisoner_time <= data.prisoner_time_min}
                        onClick={() => act('adjust_sentence_time', { delta: -5 })}
                      >
                        −5 мин.
                      </Button>
                    </Stack.Item>
                    <Stack.Item grow>
                      <Button
                        fluid
                        icon="minus"
                        disabled={!data.isAllowed || data.prisoner_time <= data.prisoner_time_min}
                        onClick={() => act('adjust_sentence_time', { delta: -1 })}
                      >
                        −1 мин.
                      </Button>
                    </Stack.Item>
                    <Stack.Item grow>
                      <Button
                        fluid
                        icon="plus"
                        disabled={!data.isAllowed || data.prisoner_time >= data.prisoner_time_max}
                        onClick={() => act('adjust_sentence_time', { delta: 1 })}
                      >
                        +1 мин.
                      </Button>
                    </Stack.Item>
                    <Stack.Item grow>
                      <Button
                        fluid
                        icon="plus"
                        disabled={!data.isAllowed || data.prisoner_time >= data.prisoner_time_max}
                        onClick={() => act('adjust_sentence_time', { delta: 5 })}
                      >
                        +5 мин.
                      </Button>
                    </Stack.Item>
                  </Stack>
                </>
              ) : (
                <NoticeBox>
                  {data.prisoner_time_display || 'Сначала добавьте статьи Space Law.'}
                </NoticeBox>
              )}
              <Divider />
              <Stack align="center">
                <Stack.Item grow>
                  <Box color="label">
                    Проверьте заключённого, статьи и обстоятельства перед запуском.
                  </Box>
                  {!canStart && (
                    <Box color="label" mt={0.5}>
                      Для запуска выберите заключённого, добавьте хотя бы одну статью и назначьте срок от 1 до 60 минут.
                    </Box>
                  )}
                </Stack.Item>
                <Stack.Item>
                  <Button
                    icon="gavel"
                    color="bad"
                    disabled={!canStart}
                    onClick={() => act('start')}
                  >
                    Начать заключение
                  </Button>
                </Stack.Item>
              </Stack>
            </Section>
          </>
        )}
      </Window.Content>
    </Window>
  );
};

const ActiveSentence = (_props: unknown) => {
  const { act, data } = useBackend<BrigTimerData>();
  return (
    <>
      <Section
        title="Заключение оформлено"
        buttons={
          <Box color={data.prisoner_hasrec ? 'good' : 'bad'}>
            <Icon
              name={data.prisoner_hasrec ? 'file-alt' : 'exclamation-triangle'}
              mr={0.5}
            />
            {data.prisoner_hasrec ? 'Запись найдена' : 'Нет записи в базе'}
          </Box>
        }
      >
        <Stack align="center">
          <Stack.Item grow>
            <Box color="label">Камера</Box>
            <Box bold>{data.cell_id}</Box>
            <Box color="label" mt={1}>
              Заключённый
            </Box>
            <Box fontSize="1.4rem" bold>
              {data.occupant}
            </Box>
            <Box color="label" mt={1}>
              Оформил: {data.brigged_by}
            </Box>
          </Stack.Item>
          <Stack.Item width="220px">
            <Box color="label">Осталось времени</Box>
            <Box fontSize="2.2rem" bold color="orange">
              {data.time_left}
            </Box>
            <Box color="label">из {data.time_set}</Box>
          </Stack.Item>
        </Stack>
        <Divider />
        <Box color="label" mb={0.5}>
          Основание заключения
        </Box>
        <Box preserveWhitespace>{data.crimes}</Box>
      </Section>

      <Section title="Действия с заключённым">
        <Stack>
          <Stack.Item>
            <Button
              icon="bolt"
              disabled={!data.isAllowed}
              onClick={() => act('flash')}
            >
              Вспышка
            </Button>
          </Stack.Item>
          <Stack.Item>
            <Button
              icon="clock"
              disabled={!data.isAllowed}
              onClick={() => act('add_timer')}
            >
              Продлить срок
            </Button>
          </Stack.Item>
          <Stack.Item>
            <Button
              icon="redo"
              disabled={!data.isAllowed}
              onClick={() => act('restart_timer')}
            >
              Перезапустить отсчёт
            </Button>
          </Stack.Item>
          <Stack.Item grow />
          <Stack.Item>
            <Button
              icon="unlock"
              color="bad"
              disabled={!data.isAllowed}
              onClick={() => act('stop')}
            >
              Освободить
            </Button>
          </Stack.Item>
        </Stack>
      </Section>
    </>
  );
};
