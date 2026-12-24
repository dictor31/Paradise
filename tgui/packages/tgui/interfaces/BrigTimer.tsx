import { useState } from 'react';
import {
  Box,
  Button,
  Divider,
  Dropdown,
  Icon,
  Input,
  NoticeBox,
  Stack,
  Table,
} from 'tgui-core/components';
import { createSearch } from 'tgui-core/string';
import { useBackend } from '../backend';
import { Window } from '../layouts';
import './BrigTimer.scss';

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
  prisoner_time: number | null;
  prisoner_time_min: number | null;
  prisoner_time_max: number | null;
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

const modifierLabels: Record<string, string> = {
  'Сотрудничество со службой безопасности': 'Сотрудничество с СБ',
};

const modifierTooltips: Record<string, string> = {
  'Явка с повинной':
    'Смягчает срок на 50%. Вместе с сотрудничеством со службой безопасности — на 75%. Смягчающие и отягчающие обстоятельства взаимно компенсируются.',
  'Сотрудничество со службой безопасности':
    'Смягчает срок на 50%. Вместе с явкой с повинной — на 75%. Смягчающие и отягчающие обстоятельства взаимно компенсируются.',
  'Отсутствие умысла':
    'Понижает категорию тяжести каждого выбранного правонарушения на одну ступень перед расчётом срока.',
  Пособничество: 'Указывает на соучастие в преступлении.',
  'Отказ от сотрудничества':
    'Увеличивает срок на 50%. Вместе с должностным преступлением — вдвое. Смягчающие и отягчающие обстоятельства взаимно компенсируются.',
  Рецидив:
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
    data.prisoner_time !== null &&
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
    <Window title={`Бриг — ${data.cell_id}`} width={920} height={760}>
      <Window.Content scrollable>
        <Box className="brig-timer">
          <Box className="brig-timer__header">
            <Box className="brig-timer__heading">Оформление заключённых</Box>
            <Box className="brig-timer__cell">Камера: {data.cell_id}</Box>
          </Box>

          <Box className="brig-timer__body">
            {data.timing ? (
              <ActiveSentence />
            ) : (
              <>
                <Box className="brig-timer__section">
                  <Box className="brig-timer__section-heading">
                    Заключённый
                    <span className="brig-timer__heading-extra">
                      Рядом: {data.spns.length}
                    </span>
                  </Box>

                  <Stack vertical>
                    <Stack.Item>
                      <Input
                        fluid
                        placeholder="Поиск заключённого..."
                        value={prisonerSearch}
                        onChange={setPrisonerSearch}
                      />
                    </Stack.Item>
                    <Stack.Item>
                      <Dropdown
                        width="100%"
                        options={visiblePrisoners}
                        selected={data.prisoner_name}
                        disabled={!data.isAllowed || !data.spns.length}
                        onSelected={(value) =>
                          act('prisoner_name', {
                            prisoner_name: value,
                          })
                        }
                      />
                    </Stack.Item>
                  </Stack>

                  <Box className="brig-timer__selection">
                    <Icon name="user" mr={0.5} />
                    {data.prisoner_name || 'Заключённый не выбран'}
                  </Box>
                </Box>

                <Box className="brig-timer__law-layout">
                  <Box className="brig-timer__law-column">
                    <Box className="brig-timer__section brig-timer__law-section">
                      <Box className="brig-timer__section-heading">
                        Космическое право
                        <span className="brig-timer__heading-extra">
                          Выбрано: {data.selected_charges.length}
                        </span>
                      </Box>

                      <Input
                        fluid
                        placeholder="Поиск по номеру или названию..."
                        value={chargeSearch}
                        onChange={setChargeSearch}
                      />

                      <Box className="brig-timer__categories">
                        {chargeGroups.map((group) => (
                          <Box
                            key={group.id}
                            className={
                              chargeGroup === group.id
                                ? 'brig-timer__category brig-timer__category--active'
                                : 'brig-timer__category'
                            }
                          >
                            <Button
                              fluid
                              selected={chargeGroup === group.id}
                              tooltip={group.tooltip}
                              onClick={() => setChargeGroup(group.id)}
                            >
                              {group.label}
                            </Button>
                          </Box>
                        ))}
                      </Box>

                      <Table mt={1}>
                        {visibleCharges.map((charge) => {
                          const selected =
                            data.selected_charges.includes(charge);

                          return (
                            <Table.Row key={charge}>
                              <Table.Cell>
                                <Box
                                  className={
                                    selected
                                      ? 'brig-timer__charge-name brig-timer__charge-name--selected'
                                      : 'brig-timer__charge-name'
                                  }
                                >
                                  {charge}
                                </Box>
                              </Table.Cell>
                              <Table.Cell
                                style={{
                                  textAlign: 'right',
                                  width: '105px',
                                }}
                              >
                                <Button
                                  icon={selected ? 'check' : 'plus'}
                                  selected={selected}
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
                    </Box>
                  </Box>

                  <Box className="brig-timer__law-column">
                    <Box className="brig-timer__section brig-timer__law-section">
                      <Box className="brig-timer__section-heading">
                        Обстоятельства дела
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
                                    className="brig-timer__modifier-button"
                                    selected={selected}
                                    icon={selected ? 'check-square' : 'square'}
                                    disabled={!data.isAllowed}
                                    tooltip={modifierTooltips[modifier]}
                                    onClick={() => toggleModifier(modifier)}
                                  >
                                    {modifierLabels[modifier] || modifier}
                                  </Button>
                                </Stack.Item>

                                {modifier === 'Рецидив' && selected && (
                                  <Stack.Item>
                                    <Button
                                      icon="edit"
                                      disabled={!data.isAllowed}
                                      tooltip="Количество предыдущих нарушений"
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
                    </Box>
                  </Box>
                </Box>

                {data.selected_charges.length > 0 && (
                  <Box className="brig-timer__section">
                    <Box className="brig-timer__section-heading">
                      Выбранные обвинения
                      <span className="brig-timer__heading-extra">
                        Всего: {data.selected_charges.length}
                      </span>
                    </Box>

                    <Stack wrap="wrap">
                      {data.selected_charges.map((charge) => (
                        <Stack.Item key={charge}>
                          <Button
                            icon="times"
                            selected
                            disabled={!data.isAllowed}
                            onClick={() => toggleCharge(charge)}
                          >
                            {charge}
                          </Button>
                        </Stack.Item>
                      ))}
                    </Stack>
                  </Box>
                )}

                <Box className="brig-timer__section">
                  <Box className="brig-timer__section-heading">
                    Назначение срока
                  </Box>

                  {hasSentenceRange &&
                  data.prisoner_time_min <= 60 &&
                  data.prisoner_time !== null &&
                  data.prisoner_time > 0 &&
                  data.prisoner_time <= 60 ? (
                    <>
                      <Box className="brig-timer__time-panel">
                        <Box>
                          <Box className="brig-timer__hint">
                            Назначенный срок
                          </Box>
                          <Stack align="baseline">
                            <Stack.Item>
                              <Box className="brig-timer__time-value">
                                {data.prisoner_time ?? '—'}
                              </Box>
                            </Stack.Item>
                            <Stack.Item>
                              <Box className="brig-timer__time-unit">минут</Box>
                            </Stack.Item>
                          </Stack>
                        </Box>
                        <Box className="brig-timer__range">
                          Допустимо: {data.prisoner_time_min}–
                          {Math.min(data.prisoner_time_max, 60)} мин.
                        </Box>
                      </Box>

                      <Stack align="center">
                        {[
                          { delta: -5, label: '−5 мин.' },
                          { delta: -1, label: '−1 мин.' },
                          { delta: 1, label: '+1 мин.' },
                          { delta: 5, label: '+5 мин.' },
                        ].map(({ delta, label }) => (
                          <Stack.Item grow key={delta}>
                            <Button
                              fluid
                              disabled={
                                !data.isAllowed ||
                                (delta < 0 &&
                                  data.prisoner_time <=
                                    data.prisoner_time_min) ||
                                (delta > 0 &&
                                  data.prisoner_time >=
                                    Math.min(data.prisoner_time_max, 60))
                              }
                              onClick={() =>
                                act('adjust_sentence_time', { delta })
                              }
                            >
                              {label}
                            </Button>
                          </Stack.Item>
                        ))}
                      </Stack>
                    </>
                  ) : hasSentenceRange && data.prisoner_time === 0 ? (
                    <NoticeBox>
                      {data.prisoner_time_display || 'Нет тюремного срока'}
                    </NoticeBox>
                  ) : (
                    <NoticeBox>
                      {data.prisoner_time_display ||
                        'Сначала добавьте статьи космического права.'}
                    </NoticeBox>
                  )}

                  <Divider />

                  <Stack align="center">
                    <Stack.Item grow>
                      <Box className="brig-timer__hint">
                        Проверьте личность, обвинения и обстоятельства.
                      </Box>
                      {!canStart && (
                        <Box className="brig-timer__validation">
                          {data.prisoner_time_min !== null &&
                          data.prisoner_time_min > 60 ? (
                            'Назначенный срок превышает 60 минут. Переведите заключённого в пермабриг.'
                          ) : (
                            'Необходимо выбрать заключённого, добавить статью и назначить срок от 1 до 60 минут.'
                          )}
                        </Box>
                      )}
                    </Stack.Item>
                    <Stack.Item>
                      <Button disabled={!canStart} onClick={() => act('start')}>
                        Начать заключение
                      </Button>
                    </Stack.Item>
                  </Stack>
                </Box>
              </>
            )}
          </Box>
        </Box>
      </Window.Content>
    </Window>
  );
};

const ActiveSentence = (_props: unknown) => {
  const { act, data } = useBackend<BrigTimerData>();

  return (
    <Box className="brig-timer__active">
      <Box className="brig-timer__section-heading">Текущий срок</Box>

      <Box className="brig-timer__active-card">
        <Box className="brig-timer__hint">Заключённый</Box>
        <Box className="brig-timer__occupant">{data.occupant}</Box>

        <Divider />

        <Stack align="center">
          <Stack.Item grow>
            <Box className="brig-timer__hint">Камера: {data.cell_id}</Box>
            <Box className="brig-timer__hint">Оформил: {data.brigged_by}</Box>
          </Stack.Item>
          <Stack.Item>
            <Box className="brig-timer__record-status">
              <Icon
                name={
                  data.prisoner_hasrec ? 'file-alt' : 'exclamation-triangle'
                }
                mr={0.5}
              />
              {data.prisoner_hasrec ? 'Запись найдена' : 'Запись не найдена'}
            </Box>
          </Stack.Item>
        </Stack>
      </Box>

      <Box className="brig-timer__timer-display">
        <Box className="brig-timer__hint">Осталось времени</Box>
        <Box className="brig-timer__active-time">{data.time_left}</Box>
        <Box className="brig-timer__hint">Из {data.time_set}</Box>
      </Box>

      <Box className="brig-timer__section">
        <Box className="brig-timer__section-heading">Причина заключения</Box>
        <Box preserveWhitespace>{data.crimes}</Box>
      </Box>

      <Box className="brig-timer__section">
        <Box className="brig-timer__section-heading">Управление</Box>
        <Stack vertical>
          <Stack.Item>
            <Button
              fluid
              icon="bolt"
              disabled={!data.isAllowed}
              onClick={() => act('flash')}
            >
              Вспышка
            </Button>
          </Stack.Item>
          <Stack.Item>
            <Button
              fluid
              icon="clock"
              disabled={!data.isAllowed}
              onClick={() => act('add_timer')}
            >
              Продлить срок
            </Button>
          </Stack.Item>
          <Stack.Item>
            <Button
              fluid
              icon="redo"
              disabled={!data.isAllowed}
              onClick={() => act('restart_timer')}
            >
              Перезапустить отсчёт
            </Button>
          </Stack.Item>
          <Stack.Item>
            <Button
              fluid
              icon="unlock"
              disabled={!data.isAllowed}
              onClick={() => act('stop')}
            >
              Освободить
            </Button>
          </Stack.Item>
        </Stack>
      </Box>
    </Box>
  );
};
